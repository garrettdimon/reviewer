# frozen_string_literal: true

require 'yaml'

require_relative 'oversights'
require_relative 'problems'
require_relative 'syntax_hint'

module Reviewer
  class Configuration
    # Provides a collection of the configured tools
    class Loader
      # Raised when the .reviewer.yml configuration file cannot be found
      class MissingConfigurationError < StandardError; end

      # Raised when the .reviewer.yml file can't be used, with everything that's wrong in it
      class InvalidConfigurationError < StandardError
        attr_reader :problems

        # @param problems [Array<Problem>] everything that's wrong
        # @param file [Pathname, String] the file they're in
        def initialize(problems, file:)
          @problems = problems
          @file = file
          super(problems.one? ? headline : "#{headline}. #{problems.join('. ')}")
        end

        # @return [String] the problem, or how many there are when each needs a line of its own
        def headline
          return "`#{@file}` has #{problems.size} problems to fix" unless problems.one?

          problem = problems.first
          ["`#{@file}`", (" line #{problem.line}" if problem.line), ": #{problem.message}"].join
        end
      end

      # Raised when the only thing wrong is a tool without a review command
      class MissingReviewCommandError < InvalidConfigurationError; end

      # What YAML reads some text as when it isn't in quotes. Any other type comes from a tag, which can hold a value.
      UNQUOTED = { 'Date' => 'date', 'Time' => 'time', 'Symbol' => 'symbol' }.freeze
      private_constant :UNQUOTED

      attr_reader :configuration, :file

      # Creates a loader instance for the configuration file
      # @param file [Pathname] the path to the configuration YAML file
      #
      # @return [Loader] a loader with parsed configuration
      # @raise [MissingConfigurationError] if the file doesn't exist
      # @raise [InvalidConfigurationError] if the YAML is malformed
      # @raise [MissingReviewCommandError] if a tool lacks a review command
      def initialize(file:)
        @file = file
        @configuration = configuration_hash

        validate_configuration
      end

      # What's in the file but ignored, such as a misspelled setting
      #
      # @return [Array<Problem>] none when Reviewer uses everything
      def warnings = @warnings ||= Oversights.new(configuration, text: @text).to_a

      # Converts the loader to its configuration hash
      #
      # @return [Hash] the parsed configuration
      def to_h = configuration

      # Loads and returns the tools configuration hash
      #
      # @return [Hash] the parsed configuration from the YAML file
      def self.configuration(file:) = new(file: file).configuration

      private

      def validate_configuration
        problems = Problems.new(configuration, text: @text).to_a
        return if problems.empty?

        type = problems.all?(&:missing_review?) ? MissingReviewCommandError : InvalidConfigurationError
        raise type.new(problems, file: file)
      end

      def refuse(description, line: nil)
        raise InvalidConfigurationError.new([Problem.new(path: [], description: description, line: line)], file: file)
      end

      def configuration_hash
        @text = File.read(file, encoding: Encoding::UTF_8)
        Psych.safe_load(@text, symbolize_names: true)
      rescue Errno::ENOENT
        raise MissingConfigurationError, "Tools configuration file couldn't be found at `#{file}`"
      rescue SystemCallError => e
        refuse "The file couldn't be read: #{e.message}"
      rescue Psych::Exception => e
        refuse explain(e), line: (e.line if e.is_a?(Psych::SyntaxError))
      rescue ArgumentError, TypeError # Its message can include a value
        refuse @text&.valid_encoding? ? "A value doesn't fit the type in its `!!` tag" : 'The file has to be saved as UTF-8'
      end

      def explain(error)
        case error
        when Psych::SyntaxError then SyntaxHint.new(error, @text).to_s
        when Psych::BadAlias then "YAML aliases, such as `*defaults`, aren't supported. Write the settings out for each tool"
        when Psych::DisallowedClass then "A value is read as a #{UNQUOTED.fetch(error.message[/\w+\z/], 'Ruby object')}, not as text. Put it in quotes"
        end
      end
    end
  end
end
