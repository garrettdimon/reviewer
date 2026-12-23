# frozen_string_literal: true

module Reviewer
  class Shell
    # Provides a structure interface for the results of running a command
    class Result
      EXIT_STATUS_CODES = {
        success: 0,
        cannot_execute: 126,
        executable_not_found: 127,
        terminated: 130
      }.freeze

      # Shells report a process killed by a signal as this value plus the signal's number
      SIGNAL_OFFSET = 128

      # @!attribute stdout
      #   @return [String, nil] standard output from the command
      # @!attribute stderr
      #   @return [String, nil] standard error from the command
      # @!attribute status
      #   @return [Process::Status, nil] the process status object
      # @!attribute exit_status
      #   @return [Integer, nil] the exit status code from the command
      attr_reader :stdout, :stderr, :status
      attr_accessor :exit_status

      # An instance of a result from running a local command. Captures the values for `$stdout`,
      #   `$stderr`, and the exit status of the command to provide a reliable way of interpreting
      #   the results for commands that otherwise use these values inconsistently.
      # @param stdout = nil [String] standard out output from a command
      # @param stderr = nil [String] standard error output from a command
      # @param status = nil [ProcessStatus] an instance of ProcessStatus for a command
      #
      # @example Using with `Open3.capture3`
      #   captured_results = Open3.capture3(command)
      #   result = Result.new(*captured_results)
      #
      # @return [self]
      def initialize(stdout = nil, stderr = nil, status = nil)
        @stdout = self.class.decode(stdout)
        @stderr = self.class.decode(stderr)
        @status = status
        @exit_status = status && (status.exitstatus || (SIGNAL_OFFSET + status.termsig))
      end

      # Builds the result for a command the system couldn't start
      # @param error [SystemCallError] what the system reported
      # @param command [String] the command, which the error itself doesn't always name
      #
      # @return [Result] a result with the status a shell would give, and the system's message unless
      #   the command is missing, which the status already says
      def self.from_start_error(error, command)
        missing = error.is_a?(Errno::ENOENT)
        message = error.class.new(command[0, 200]).message unless missing
        status = EXIT_STATUS_CODES[missing ? :executable_not_found : :cannot_execute]
        new(nil, message).tap { |result| result.exit_status = status }
      end

      # Ruby labels command output with the locale's encoding, which is US-ASCII under `LC_ALL=C`
      # or an unrecognized locale. Tools overwhelmingly emit UTF-8, so output is read as UTF-8
      # regardless of locale, and bytes that aren't valid UTF-8 are replaced so that later string
      # operations can't raise. Passthrough output reaches the terminal before this, unchanged.
      # @param text [String, nil] raw output from a command
      #
      # @return [String, nil] valid UTF-8 text
      def self.decode(text) = text && String.new(text, encoding: Encoding::UTF_8).scrub

      # Whether the command ran to its own end, so its exit status is its own answer
      #
      # @return [Boolean] false if it couldn't be executed or a signal ended it
      def finished? = !cannot_execute? && (status.nil? || !status.exitstatus.nil?)

      # Determines if running the command again by hand could show anything more
      #
      # @return [Boolean] true if the exit status code is greater than or equal to 126
      def rerunnable? = exit_status < EXIT_STATUS_CODES[:cannot_execute]

      # Determines whether a command exists but can't be executed, whether the system or a shell said so
      #
      # @return [Boolean] true if the exit sttaus code equals 126
      def cannot_execute? = exit_status == EXIT_STATUS_CODES[:cannot_execute]

      # Determines whether the command failed because the executable cannot be found. Since this is
      # an error that can be corrected fairly predictably and easily, it provides the ability to
      # tailor the error guidance to help folks recover
      #
      # @return [Boolean] true if the exit status code is 127
      def executable_not_found? = exit_status == EXIT_STATUS_CODES[:executable_not_found]

      # Returns a string representation of the result
      #
      # @return [String] stdout if present, otherwise stderr
      def to_s
        [stderr, stdout].compact.join("\n").strip
      end
    end
  end
end
