# frozen_string_literal: true

module Reviewer
  class Configuration
    # Something in `.reviewer.yml` that Reviewer can't use, and how to write it instead. The value itself is
    # never shown, because it can be private and this ends up in CI logs.
    #
    # @!attribute path
    #   @return [Array<String, Symbol>] the tool, then the setting and the group it's in
    # @!attribute description
    #   @return [String] what's wrong and what's needed
    # @!attribute example
    #   @return [String, nil] YAML that works
    # @!attribute line
    #   @return [Integer, nil] where it is in the file, when that's known
    Problem = Struct.new(:path, :description, :example, :line, keyword_init: true) do
      # @return [String, nil] the tool it's about
      def tool = path.first && one_line(path.first)

      # @return [String, nil] the setting as written in the docs, such as `files.pattern`
      def setting = path.size > 1 ? path.drop(1).join('.') : nil

      # @return [String] the problem on a single line, without its line number
      def message = one_line([description, example && "For example: `#{example}`"].compact.join('. '))

      # @return [Boolean] whether it's a tool without a review command
      def missing_review? = setting == 'commands.review'

      def to_s = [("Line #{line}" if line), message].compact.join(': ')

      # @return [String] the problem on its own line, for a file that can be used
      def warning = "#{Configuration::DEFAULT_CONFIG_FILE_NAME}#{" line #{line}" if line}: #{message}"

      # @return [Hash] the problem for the JSON error report
      def to_h = { line: line, tool: tool, setting: setting, message: message }.compact

      private

      def one_line(text) = text.to_s.split.join(' ')
    end
  end
end
