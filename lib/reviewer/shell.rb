# frozen_string_literal: true

require 'open3'
require 'pty'

require_relative 'shell/result'
require_relative 'shell/timer'

module Reviewer
  # Handles running, timing, and capturing results for a command
  class Shell
    extend Forwardable

    # Lines that can wait to be shown before the command has to wait too, so output doesn't queue up
    # without limit while the stream is paused
    LINES_AHEAD = 100_000

    READ_SIZE = 16_384
    private_constant :LINES_AHEAD, :READ_SIZE

    attr_reader :timer, :result, :captured_results

    def_delegators :@result, :exit_status

    # Initializes a Reviewer shell for running and benchmarking commands, and capturing output
    # @param stream [IO] the output stream for direct (passthrough) output
    #
    # @return [Shell] a shell instance for running and benchmarking commands
    def initialize(stream: $stdout)
      @stream = stream
      @timer = Timer.new
      @result = Result.new
      @captured_results = nil
    end

    # Run a command via PTY, streaming output in real-time while capturing it for later use
    # (e.g. failed file extraction). PTY allocates a pseudo-terminal so the child process
    # preserves ANSI colors. When there isn't one, output goes through a pipe.
    # @param command [String] the command to run
    #
    # @return [Result] the captured result including stdout and exit status
    def direct(command)
      command = String(command)

      reader, _writer, pid = start(command) { spawn(command) }
      return result unless pid

      output = stream(reader)
      _, status = Process.waitpid2(pid)
      @result = Result.new(output, nil, status)
    end

    # Captures and times the preparation command execution
    # @param command [String, Command] the command to run
    #
    # @return [Result] the captured result including stdout, stderr, and exit status
    def capture_prep(command) = timer.record_prep { capture_results(command) }

    # Captures and times the main command execution
    # @param command [String, Command] the command to run
    #
    # @return [Result] the captured result including stdout, stderr, and exit status
    def capture_main(command) = timer.record_main { capture_results(command) }

    private

    # The command's input is empty, because nothing typed here would reach it and it would wait forever.
    #
    # Ruby raises a RuntimeError, before running anything, when a sandbox doesn't allow a terminal or
    # the system has none left
    def spawn(command)
      PTY.spawn(command, in: File::NULL)
    rescue RuntimeError
      spawn_without_terminal(command)
    end

    def spawn_without_terminal(command)
      reader, writer = IO.pipe
      [reader, nil, Process.spawn(command, in: File::NULL, %i[out err] => writer)]
    ensure
      writer&.close
    end

    # Shows output as it arrives while reading on a separate thread, so a stream that's waiting on a
    # pager doesn't hold up reading. macOS throws away what's unread shortly after a command exits.
    def stream(reader)
      output = +''
      lines = SizedQueue.new(LINES_AHEAD)
      reading = Thread.new do
        Thread.current.report_on_exception = false # Joining raises it here instead
        read_lines(reader, lines)
      end

      while (line = lines.pop&.force_encoding(Encoding::UTF_8))
        @stream.print line
        output << line
      end
      reading.join
      output
    ensure
      reading&.kill
    end

    # Linux ends a terminal's output with an error, not an end of file, and `each_line` would then lose a
    # last line that has no line break.
    def read_lines(reader, lines)
      unfinished = String.new
      loop do
        ending, line_break, rest = reader.readpartial(READ_SIZE).rpartition("\n")
        unless line_break.empty?
          (unfinished << ending << line_break).each_line { |line| lines << line }
          unfinished = String.new
        end
        unfinished << rest
      end
    rescue EOFError, Errno::EIO
      lines << unfinished unless unfinished.empty?
    ensure
      lines.close
    end

    # Open3.capture3 returns stdout, stderr, and status separately. Keeping them
    # separate matters for FailedFiles, which merges the streams intentionally
    # when scanning for file paths after a failure.
    def capture_results(command)
      command = String(command)

      @captured_results = start(command) { Open3.capture3(command) }
      @captured_results ? @result = Result.new(*@captured_results) : result
    end

    # Yields to start a command. When the system can't, its error becomes the result.
    def start(command)
      yield
    rescue SystemCallError => e
      @result = Result.from_start_error(e, command)
      nil
    end
  end
end
