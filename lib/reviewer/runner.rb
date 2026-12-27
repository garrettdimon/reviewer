# frozen_string_literal: true

require_relative 'runner/failed_files'
require_relative 'runner/formatter'
require_relative 'runner/guidance'
require_relative 'runner/result'
require_relative 'runner/strategies/captured'
require_relative 'runner/strategies/passthrough'

module Reviewer
  # Wrapper for executng a command and printing the results
  class Runner
    extend Forwardable

    # @!attribute strategy
    #   @return [Class] the strategy class for running the command (Captured or Passthrough)
    attr_reader :strategy, :command, :shell

    # @!attribute [r] failed_preparation
    #   @return [Hash, nil] the `prepare` command that ran and failed, with its exit status and output
    attr_reader :failed_preparation

    def_delegators :@command, :tool
    def_delegators :@shell, :result, :timer
    def_delegators :result, :exit_status, :stdout, :stderr, :rerunnable?

    # Creates a wrapper for running commands through Reviewer in order to provide a more accessible
    #   API for recording execution time and interpreting the results of a command in a more
    #   generous way so that non-zero exit statuses can still potentially be passing.
    # @param tool [Symbol] the key for the desired tool to run
    # @param command_type [Symbol] the key for the type of command to run
    # @param strategy [Runner::Strategies] how to execute and handle the results of the command
    # @param context [Context] the shared runtime dependencies (arguments, output, history)
    # @param remaining_files [Array<String>, nil] what a retry still has to check, now that its first
    #   files passed. The tool is already prepared.
    # @param failed_preparation [Hash, nil] how that preparation failed, if it did
    #
    # @return [self]
    def initialize(tool, command_type, strategy = Strategies::Captured, context:, remaining_files: nil, failed_preparation: nil)
      @command = Command.new(tool, command_type, context: context, files: remaining_files)
      @prepared = !remaining_files.nil?
      @failed_preparation = failed_preparation
      @strategy = strategy
      @shell = Shell.new(stream: context.output.printer.stream)
      @context = context
      @skipped = false
      @missing = false
    end

    # The output channel for displaying content, delegated from context.
    #
    # @return [Output]
    def output = @context.output

    # Display formatter for runner-specific output (tool summary, success, failure, etc.)
    # Computed rather than stored to avoid exceeding instance variable threshold.
    #
    # @return [Runner::Formatter]
    def formatter = @formatter ||= Runner::Formatter.new(output)

    # Whether this runner is operating in streaming mode
    #
    # @return [Boolean] true if output should be streamed
    def streaming? = @context.arguments.streaming?

    # Executes the command and returns the exit status
    #
    # @return [Integer] the exit status from the command
    def run
      # Skip if the tool can't be limited to the requested files. The end of the run says why.
      if command.skip?
        @skipped = true
        return 0
      end

      # Show which tool is running
      identify_tool

      # Use the provided strategy to run the command
      execute_strategy

      # Handle the result based on whether the tool was found
      result.executable_not_found? ? handle_missing : handle_result
    end

    # Whether this runner was skipped due to no matching files
    #
    # @return [Boolean] true if the tool was skipped
    def skipped? = @skipped == true

    # Whether this runner's executable was not found (exit status 127)
    #
    # @return [Boolean] true if the tool was missing
    def missing? = @missing == true

    # Some review tools return a range of non-zero exit statuses and almost never return 0.
    # (`yarn audit` is a good example.) Those tools can be configured to accept a non-zero exit
    # status so they aren't constantly considered to be failing over minor issues.
    #
    # But when other command types (prepare, install, format) are run, they either succeed or they
    # fail. With no shades of gray in those cases, anything other than a 0 is a failure.
    #
    # Neither does a command that couldn't start or was killed: its status isn't the tool's answer.
    #
    # Skipped tools are always considered successful.
    def success?
      return true if skipped?

      command.type == :review && result.finished? ? exit_status <= tool.max_exit_status : exit_status.zero?
    end

    def failure? = !success?

    # Extracts file paths from stdout/stderr for failed-file tracking
    #
    # @return [Array<String>] file paths found in the command output
    def failed_files
      FailedFiles.new(stdout, stderr).to_a
    end

    # Runs what a retry still has to check after this passed, whose result is then the tool's result
    #
    # @return [Runner] the finished runner to report, which is this one when nothing's left to check
    def finish_retry
      remaining = command.remaining_files
      return self if remaining.nil? || failure?

      stream_output { formatter.checking_the_rest }
      Runner.new(tool, command.type, strategy, context: @context, remaining_files: remaining,
                                               failed_preparation: failed_preparation).tap(&:run)
    end

    # Prints the tool name and description to the console as a frame of reference.
    # Only displays in streaming mode; non-streaming strategies handle their own output.
    #
    # @return [void]
    def identify_tool
      stream_output { formatter.tool_summary(tool) }
    end

    # Runs the relevant strategy to either capture or pass through command output.
    #
    # @return [void]
    def execute_strategy
      # Run the provided strategy
      strategy.new(self).tap do |run_strategy|
        run_strategy.run if prepared?(run_strategy)
      end
    end

    # Runs the preparation step when it's due. One that can't be started is the tool's result, since
    # running the tool would hide it. One that runs and fails doesn't stop the tool, but its result says so.
    # Either is tried again next time.
    #
    # @return [Boolean] false if the preparation couldn't be started
    def prepared?(run_strategy)
      return true unless run_prepare_step?

      run_strategy.prepare
      if result.cannot_execute?
        @reported_command = prepare_command
        return false
      end

      result.exit_status.zero? ? update_last_prepared_at : note_failed_preparation
      true
    end

    # The command the result describes: the main one, unless the preparation couldn't be started
    #
    # @return [Command] the last command that was tried
    def reported_command = @reported_command || command

    # Determines whether a preparation step should be run before the primary command. If/when the
    #   primary command is a `:prepare` command, then it shouldn't run twice. So it skips what would
    #   be a superfluous run of the preparation.
    #
    # @return [Boolean] true the primary command is not prepare and the tool needs to be prepare
    def run_prepare_step? = command.type != :prepare && !@prepared && tool.prepare?

    # Creates_an instance of the prepare command for a tool
    #
    # @return [Comman] the current tool's prepare command
    def prepare_command = @prepare_command ||= Command.new(tool, :prepare, context: @context)

    # Updates the 'last prepared at' timestamp that Reviewer uses to know if a tool's preparation
    #   step is stale and needs to be run again.
    #
    # @return [Time] the timestamp `last_prepared_at` is updated to
    def update_last_prepared_at = tool.last_prepared_at = Time.now

    # Saves the last 5 elapsed times for the commands used this run by using the raw command as a
    #   unique key. This enables the ability to compare times across runs while taking into
    #   consideration that different iterations of the command may be running on fewer files. So
    #   comparing a full run to the average time for a partial run wouldn't be helpful. By using the
    #   raw command string, it will always be apples to apples.
    #
    # @return [void]
    def record_timing
      tool.record_timing(prepare_command, timer.prep)
      tool.record_timing(command, timer.main)
    end

    # Uses the result of the runner to determine what, if any, guidance to display to help the user
    #   get back on track in the event of an unsuccessful run.
    #
    # @return [Guidance] the relevant guidance based on the result of the runner
    def guidance = @guidance ||= Guidance.new(command: command, result: result, context: @context)

    # Builds an immutable Result object from the current runner state
    #
    # @return [Runner::Result] the result of running this tool
    def to_result
      Result.from_runner(self)
    end

    private

    # Kept now because the tool's own result replaces it
    def note_failed_preparation
      @failed_preparation = { command: prepare_command.string, exit_status: exit_status, stdout: stdout, stderr: stderr }.compact
    end

    # Yields the block only when in streaming mode.
    # Centralizes the streaming guard so display methods don't each check independently.
    #
    # @return [void]
    def stream_output
      yield if streaming?
    end

    # Marks the tool as missing and shows a skip message
    #
    # @return [Integer] the exit status from the command
    def handle_missing
      @missing = true
      stream_output { formatter.skipped('not installed') }
      exit_status
    end

    # Shows failure guidance if needed and returns the exit status
    #
    # @return [Integer] the exit status from the command
    def handle_result
      stream_output { guidance.show } if failure?
      exit_status
    end
  end
end
