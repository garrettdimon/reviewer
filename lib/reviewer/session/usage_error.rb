# frozen_string_literal: true

module Reviewer
  class Session
    # A request Reviewer can't honor, described once so text and JSON always say the same thing
    #
    # @!attribute code
    #   @return [String] the stable identifier for the problem
    # @!attribute problem
    #   @return [String] what went wrong
    # @!attribute fix
    #   @return [String, nil] how to fix it, which JSON includes in the message
    # @!attribute suggestions
    #   @return [Hash, nil] the closest known name for each unrecognized one
    # @!attribute hint
    #   @return [String, nil] what may have been meant, which JSON keeps apart from the message
    # @!attribute problems
    #   @return [Array<Configuration::Problem>, nil] each problem in the configuration file
    # @!attribute warnings
    #   @return [Array<Configuration::Problem>, nil] what's ignored in the configuration file
    UsageError = Struct.new(:code, :problem, :fix, :suggestions, :hint, :problems, :warnings, keyword_init: true) do
      # @return [Hash] the documented JSON error report
      def to_h
        message = [problem, *each_problem, fix].compact.join('. ')
        Report.error(code: code, message: message, suggestions: suggestions, hint: hint, problems: problems&.map(&:to_h))
              .merge(Report.warnings_data(warnings))
      end

      # @return [Array<String>] what to do about it, one line each
      def advice
        corrections = suggestions.to_h.map { |name, known| "#{name}: did you mean '#{known}'?" }
        [*each_problem, fix, *corrections, hint].compact
      end

      private

      # A single one is already in `problem`
      def each_problem = problems.to_a.size > 1 ? problems.map(&:to_s) : []
    end
  end
end
