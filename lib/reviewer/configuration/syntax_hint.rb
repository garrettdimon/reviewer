# frozen_string_literal: true

module Reviewer
  class Configuration
    # Explains a YAML mistake by looking at its line, because the parser says the same thing about different mistakes
    class SyntaxHint
      # @param error [Psych::SyntaxError] the parser's error
      # @param file [Pathname, String] the file it's in
      #
      # @return [SyntaxHint]
      def initialize(error, file)
        @error = error
        @text = File.readlines(file.to_s, encoding: Encoding::UTF_8)[error.line - 1].to_s.scrub
      end

      def to_s = [reason, advice].compact.join('. ')

      private

      def reason = "This isn't valid YAML: #{[@error.problem, @error.context].compact.join(' ')}"

      def advice
        return 'Indent with spaces, not tabs' if @text.match?(/\A *\t/)

        'Put a value that contains a colon and a space in quotes' if @text.match?(/\A\s*[\w-]+: +[^'"\[{|>#\s].*: /)
      end
    end
  end
end
