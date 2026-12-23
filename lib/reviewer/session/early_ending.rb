# frozen_string_literal: true

module Reviewer
  class Session
    # Decides whether a valid request leaves nothing to run, and says why. Text and JSON both report
    # this, so they always agree on when a run ends early and on the reason.
    class EarlyEnding
      NO_TOOLS = 'No matching tools found'

      attr_reader :command_type, :context, :tools
      private :command_type, :context, :tools

      # @param command_type [Symbol] the requested command (:review or :format)
      # @param context [Context] the shared runtime dependencies
      # @param tools [Tools] the collection of configured tools
      #
      # @return [EarlyEnding]
      def initialize(command_type, context:, tools:)
        @command_type = command_type
        @context = context
        @tools = tools
      end

      # Why nothing will run
      #
      # @return [String, nil] the reason, or nil when at least one tool should be tried
      def message = @message ||= find_message

      # What was asked for and what exists, when the two don't meet
      #
      # @return [Array<String>] lines to show with the message, which may be none
      def details
        return [] unless message == NO_TOOLS

        [
          labelled('Requested', arguments.keywords.provided + arguments.tags.to_a),
          labelled('Available', tools.all.map { |tool| tool.key.to_s })
        ].compact
      end

      # The tools the request selected, looked up once because `failed` reads the history file
      #
      # @return [Array<Tool>] the selected tools
      def current_tools = @current_tools ||= tools.current

      private

      def find_message
        return nothing_to_retry_message if nothing_to_retry?
        return "No reviewable #{file_keywords.join(', ')} files found" if no_files?
        return NO_TOOLS if no_tools?

        "No tools support the requested #{command_type} command" if no_commands?
      end

      def arguments = context.arguments
      def file_keywords = arguments.files.keywords

      def labelled(label, names) = ("#{label}: #{names.join(', ')}" if names.any?)

      def nothing_to_retry?
        keywords = arguments.keywords

        keywords.failed? &&
          tools.failed_from_history.empty? &&
          keywords.for_tool_names.empty? &&
          keywords.for_tags.empty? &&
          arguments.tags.to_a.empty?
      end

      def nothing_to_retry_message
        reviewed = tools.all.any? { |tool| context.history.get(tool.key, :last_status) }
        reviewed ? 'No failures to retry' : 'No previous run found'
      end

      def no_files? = file_keywords.any? && arguments.files.to_a.empty?
      def no_tools? = current_tools.empty?
      def no_commands? = current_tools.none? { |tool| tool.command?(command_type) }
    end
  end
end
