# frozen_string_literal: true

require 'test_helper'
require 'timeout'

module Reviewer
  class ShellTest < Minitest::Test
    WARNING_SIGN = "printf '\\342\\232\\240 1 warning\\n'"

    # macOS can lose what a command prints when it ends almost instantly, so this one doesn't
    GREETING = 'sleep 0.1; echo hello'

    # Waits before taking more output, like a pager
    class PausedStream < StringIO
      def print(...)
        sleep 0.8 if pos.zero?
        super
      end
    end

    def setup
      @shell = Shell.new
    end

    def test_direct
      # Shell doesn't need a command because it runs it directly
      capture_subprocess_io do
        @shell.direct('ls')
      end
      refute_nil @shell.result
      assert_equal 0, @shell.exit_status
    end

    def test_prep_timing
      assert_nil @shell.timer.prep

      @shell.capture_main('ls')
      @shell.capture_prep('ls -la')

      refute_nil @shell.timer
      refute_nil @shell.timer.prep
    end

    def test_main_timing
      assert_nil @shell.timer.main

      @shell.capture_main('ls')
      @shell.capture_prep('ls -la')

      refute_nil @shell.timer
      refute_nil @shell.timer.main
    end

    def test_total_timing
      assert_equal 0, @shell.timer.total

      @shell.capture_main('ls')
      @shell.capture_prep('ls -la')

      refute_nil @shell.timer
      refute_nil @shell.timer.total
    end

    def test_capturing_results
      assert_nil @shell.result.stdout

      @shell.capture_main('ls')
      @shell.capture_prep('ls -la')

      refute_nil @shell.result
      refute_nil @shell.result.stdout
    end

    def test_direct_captures_stdout
      capture_subprocess_io do
        @shell.direct(GREETING)
      end
      assert_includes @shell.result.stdout, 'hello'
    end

    def test_direct_preserves_real_exit_status
      capture_subprocess_io do
        @shell.direct('exit 2')
      end
      assert_equal 2, @shell.exit_status
    end

    def test_running_direct_command_returns_zero_on_success
      capture_subprocess_io { @shell.direct('ls') }
      assert_equal 0, @shell.exit_status
    end

    def test_running_direct_command_returns_127_for_missing_command
      capture_subprocess_io { @shell.direct('very_unlikely_to_exist_command') }
      assert_equal 127, @shell.exit_status
    end

    def test_capture_main_returns_127_for_missing_command
      @shell.capture_main('very_unlikely_to_exist_command')
      assert_equal 127, @shell.exit_status
      assert @shell.result.executable_not_found?
    end

    def test_direct_writes_to_injected_stream
      stream = StringIO.new
      shell = Shell.new(stream: stream)
      shell.direct(GREETING)
      assert_includes stream.string, 'hello'
    end

    def test_direct_keeps_the_last_line_when_the_stream_pauses
      stream = PausedStream.new
      shell = Shell.new(stream: stream)

      with_script("puts 'first'\n$stdout.flush\nsleep 0.1\nputs 'the error'\nexit 1") { |command| shell.direct(command) }

      assert_includes shell.result.stdout, 'the error'
      assert_includes stream.string, 'the error'
      assert_equal 1, shell.exit_status
    end

    def test_direct_stops_reading_when_the_stream_closes
      stream = StringIO.new
      stream.define_singleton_method(:print) { |*| raise Errno::EPIPE }
      threads = Thread.list

      assert_raises(Errno::EPIPE) { Shell.new(stream: stream).direct("#{GREETING}; sleep 1") }

      (Thread.list - threads).each { |thread| assert thread.join(0.5), 'Still reading' }
    end

    def test_direct_reports_an_error_while_reading
      reader = StringIO.new
      reader.define_singleton_method(:readpartial) { |*| raise IOError, 'closed stream' }

      PTY.stub(:spawn, [reader, StringIO.new, 0]) do
        assert_raises(IOError) { Shell.new(stream: StringIO.new).direct('ls') }
      end
    end

    def test_direct_keeps_a_last_line_without_a_line_break
      stream = StringIO.new
      shell = Shell.new(stream: stream)
      shell.direct("printf 'first\\na.rb:1: bad'; sleep 0.1; exit 1")

      assert_equal "first\r\na.rb:1: bad", shell.result.stdout
      assert_equal shell.result.stdout, stream.string
    end

    # Pieces can end anywhere, even inside a character
    def test_direct_keeps_the_last_line_when_linux_ends_the_output_with_an_error
      pieces = ['fir', "st\n\xE2", "\x9A\xA0 a.rb:1: bad"]
      reader = Object.new
      reader.define_singleton_method(:readpartial) { |*| pieces.shift&.b || raise(Errno::EIO) }
      shell = Shell.new(stream: StringIO.new)

      PTY.stub(:spawn, [reader, nil, Process.spawn('true')]) { shell.direct('ls') }

      assert_equal "first\n\u26A0 a.rb:1: bad", shell.result.stdout
    end

    def test_direct_runs_the_command_once_without_a_terminal
      Dir.mktmpdir do |dir|
        runs = File.join(dir, 'runs')
        stream = StringIO.new
        shell = Shell.new(stream: stream)

        without_a_terminal { shell.direct("echo ran >> #{runs}; echo output; echo problem >&2; exit 2") }

        assert_equal "output\nproblem\n", stream.string
        assert_equal stream.string, shell.result.stdout
        assert_equal 2, shell.exit_status
        assert_equal "ran\n", File.read(runs)
      end
    end

    def test_direct_ends_a_command_that_waits_for_typing
      Timeout.timeout(10) { @shell.direct('read answer || exit 3') }

      assert_equal 3, @shell.exit_status
    end

    def test_direct_shows_output_in_a_terminal
      shell = Shell.new(stream: StringIO.new)
      shell.direct('test -t 1 && test -t 2 && sleep 0.1 && echo terminal')

      assert_includes shell.result.stdout, 'terminal'
    end

    def test_direct_returns_127_for_missing_command_without_a_terminal
      without_a_terminal { @shell.direct('very_unlikely_to_exist_command') }

      assert_equal 127, @shell.exit_status
      assert @shell.result.executable_not_found?
    end

    def test_capture_main_decodes_non_ascii_output_as_utf8_under_ascii_locale
      with_default_external(Encoding::US_ASCII) { @shell.capture_main(WARNING_SIGN) }

      assert_equal Encoding::UTF_8, @shell.result.stdout.encoding
      assert_equal "\u26A0 1 warning\n", @shell.result.stdout
    end

    def test_capture_main_decodes_stderr_as_utf8_under_ascii_locale
      with_default_external(Encoding::US_ASCII) { @shell.capture_main("#{WARNING_SIGN} >&2") }

      assert_equal "\u26A0 1 warning\n", @shell.result.stderr
    end

    def test_direct_decodes_non_ascii_output_as_utf8_under_ascii_locale
      shell = Shell.new(stream: StringIO.new)
      with_default_external(Encoding::US_ASCII) { shell.direct(WARNING_SIGN) }

      assert_equal Encoding::UTF_8, shell.result.stdout.encoding
      assert_includes shell.result.stdout, "\u26A0 1 warning"
    end

    private

    # As in a sandbox that doesn't allow one, or when the system has none left
    def without_a_terminal(&)
      PTY.stub(:spawn, ->(*) { raise "can't get Master/Slave device" }, &)
    end

    # Yields a command that starts Ruby directly. One that goes through a shell doesn't lose output.
    def with_script(source)
      Tempfile.create(['script', '.rb']) do |file|
        file.write(source)
        file.close
        yield "ruby --disable-gems #{file.path}"
      end
    end
  end
end
