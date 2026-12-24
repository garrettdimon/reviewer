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
    UsageError = Struct.new(:code, :problem, :fix, :suggestions, :hint, keyword_init: true) do
      # @return [Hash] the documented JSON error report
      def to_h
        message = [problem, fix].compact.join('. ')
        Report.error(code: code, message: message, suggestions: suggestions, hint: hint)
      end

      # @return [Array<String>] what to do about it, one line each
      def advice
        corrections = suggestions.to_h.map { |name, known| "#{name}: did you mean '#{known}'?" }
        [fix, *corrections, hint].compact
      end
    end
  end
end
