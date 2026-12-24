# frozen_string_literal: true

module Reviewer
  class Runner
    # Immutable value object representing the result of running a single tool
    #
    # @!attribute [r] tool_key
    #   @return [Symbol] the unique identifier for the tool
    # @!attribute [r] tool_name
    #   @return [String] the human-readable name of the tool
    # @!attribute [r] command_type
    #   @return [Symbol] the type of command run (:review, :format, etc.)
    # @!attribute [r] command_string
    #   @return [String, nil] the full command string that was executed
    # @!attribute [r] state
    #   @return [Symbol] the canonical result state (:passed, :failed, :skipped, :missing, :not_run)
    # @!attribute [r] success
    #   @return [Boolean] compatibility value derived from state; true only for passed results
    # @!attribute [r] exit_status
    #   @return [Integer, nil] the exit status code from the command
    # @!attribute [r] duration
    #   @return [Float, nil] the execution time in seconds
    # @!attribute [r] stdout
    #   @return [String, nil] the standard output from the command
    # @!attribute [r] stderr
    #   @return [String, nil] the standard error from the command
    # @!attribute [r] skipped
    #   @return [Boolean, nil] compatibility value that is true only for skipped results
    # @!attribute [r] missing
    #   @return [Boolean, nil] compatibility value that is true only for missing results
    Result = Struct.new(
      :tool_key,
      :tool_name,
      :command_type,
      :command_string,
      :success,
      :exit_status,
      :duration,
      :stdout,
      :stderr,
      :skipped,
      :missing,
      :summary_pattern,
      :summary_label,
      :state,
      keyword_init: true
    ) do
      # Freeze on initialization to maintain immutability like Data.define
      def initialize(state: nil, success: nil, skipped: nil, missing: nil, **attributes)
        state ||= [[:skipped, skipped], [:missing, missing], [:passed, success == true], [:failed, success == false]]
                  .find(&:last)&.first
        raise ArgumentError, "Unknown result state: #{state.inspect}" unless Result::STATES.include?(state)

        super(**attributes, state: state, success: success, skipped: skipped, missing: missing)
        validate_legacy_values
        normalize_legacy_values
        freeze
      end

      # Builds an immutable Result from a runner's current state.
      # @param runner [Runner] the runner after command execution
      #
      # @return [Result] an immutable result for reporting
      def self.from_runner(runner)
        if runner.skipped?
          build_skipped(runner)
        elsif runner.missing?
          build_missing(runner)
        else
          build_executed(runner)
        end
      end

      # Builds a result for a tool that fail-fast prevented from running.
      # @param tool [Tool] the selected tool that did not run
      # @param command_type [Symbol] the requested command type
      #
      # @return [Result] an immutable not-run result
      def self.not_run(tool:, command_type:)
        new(
          tool_key: tool.key,
          tool_name: tool.name,
          command_type: command_type,
          command_string: nil,
          state: :not_run,
          exit_status: nil,
          duration: nil,
          stdout: nil,
          stderr: nil
        )
      end

      def self.base_attributes(runner)
        tool = runner.tool
        {
          tool_key: tool.key,
          tool_name: tool.name,
          command_type: runner.command.type,
          command_string: runner.reported_command.string
        }
      end

      def self.build_skipped(runner)
        tool = runner.tool
        new(
          tool_key: tool.key,
          tool_name: tool.name,
          command_type: runner.command.type,
          command_string: nil,
          state: :skipped,
          exit_status: nil, duration: nil, stdout: nil, stderr: nil
        )
      end

      def self.build_missing(runner)
        shell_result = runner.shell.result
        new(
          **base_attributes(runner),
          state: :missing,
          exit_status: shell_result.exit_status, duration: 0,
          stdout: shell_result.stdout, stderr: shell_result.stderr
        )
      end

      def self.build_executed(runner)
        shell = runner.shell
        shell_result = shell.result
        settings = runner.tool.settings
        new(
          **base_attributes(runner),
          state: runner.success? ? :passed : :failed,
          exit_status: shell_result.exit_status,
          duration: shell.timer.total_seconds,
          stdout: shell_result.stdout, stderr: shell_result.stderr,
          summary_pattern: settings.summary_pattern,
          summary_label: settings.summary_label
        )
      end

      private_class_method :base_attributes, :build_skipped, :build_missing, :build_executed

      def passed? = state?(:passed)
      def failed? = state?(:failed)
      def not_run? = state?(:not_run)
      def success? = state?(:passed)
      def skipped? = state?(:skipped)
      def missing? = state?(:missing)

      def state?(value) = state == value
      private :state?

      # Whether this result represents a tool that actually ran
      #
      # @return [Boolean] true if the tool was executed
      def executed? = passed? || failed?

      # Extracts a short summary detail from stdout for display purposes.
      # Each tool type may have its own summary format (test count, offense count, etc.)
      #
      # @return [String, nil] a brief summary or nil if no detail can be extracted
      def detail_summary
        return nil unless summary_pattern && summary_label

        match = stdout&.match(/#{summary_pattern}/i)
        return nil unless match

        summary_label.gsub(/\\(\d+)/) do
          capture = match[Regexp.last_match(1).to_i]
          return nil unless capture

          capture
        end
      rescue RegexpError
        nil
      end

      # Converts the result to a hash suitable for serialization
      #
      # @return [Hash] serialized result; skipped and not-run execution fields remain explicit nils
      def to_h
        attributes = serialized_attributes

        return attributes.compact unless skipped? || not_run?

        attributes.compact.merge(attributes.slice(:command, :exit_status, :duration, :stdout, :stderr))
      end

      private

      def validate_legacy_values
        conflicting_flags = [[self[:skipped], :skipped], [self[:missing], :missing]]
                            .select(&:first).map(&:last).any? { |value| value != state }
        conflicting_success = { true => :failed, false => :passed }.fetch(self[:success]) { nil } == state
        return unless conflicting_flags || conflicting_success

        raise ArgumentError, 'Result state conflicts with legacy values'
      end

      # Assigns unconditionally so the stored members are a pure function of
      # state. A partial assignment left the caller's argument in place, so two
      # results with identical states compared unequal through Struct#==.
      def normalize_legacy_values
        self[:success] = passed?
        self[:skipped] = (true if skipped?)
        self[:missing] = (true if missing?)
      end

      def serialized_attributes
        {
          tool: tool_key,
          name: tool_name,
          command_type: command_type,
          command: command_string,
          state: state,
          success: success,
          exit_status: exit_status,
          duration: duration,
          stdout: stdout,
          stderr: stderr,
          skipped: skipped,
          missing: missing,
          detail_summary: detail_summary
        }
      end
    end

    Result::STATES = %i[passed failed skipped missing not_run].freeze
  end
end
