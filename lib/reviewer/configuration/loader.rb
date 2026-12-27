# frozen_string_literal: true

require 'yaml'

module Reviewer
  class Configuration
    # Provides a collection of the configured tools
    class Loader
      # Raised when the .reviewer.yml configuration file cannot be found
      class MissingConfigurationError < StandardError; end

      # Raised when the .reviewer.yml file can't be read as a mapping of tools
      class InvalidConfigurationError < StandardError; end

      # Raised when a configured tool is missing a required review command
      class MissingReviewCommandError < StandardError; end

      # Only what can't be used is refused. A list of flags works, for example, and false leaves a setting out.
      SETTING_TYPES = {
        env: [Hash, Array, NilClass, FalseClass],
        flags: [Hash, Array, NilClass, FalseClass],
        files: [Hash, NilClass],
        summary: [Hash, NilClass]
      }.freeze

      # Settings that have to be text, by the setting they're under
      TEXT_SETTINGS = {
        files: %i[flag separator pattern map_to_tests],
        commands: %i[format prepare install]
      }.freeze

      # What a shell accepts as the name of a variable
      VARIABLE_NAME = /\A\s*[a-z_]\w*\s*\z/i

      # Commands under `files` that replace the main ones when files are requested
      FILE_COMMANDS = %i[review format].freeze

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

      # Whether all configured tools have a review command
      #
      # @return [Boolean] true if every tool has a review command configured
      def review_commands_present?
        configuration.values.all? { |tool| review_command?(tool) }
      end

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
        raise InvalidConfigurationError, "Tools configuration file (#{file}) must contain a mapping of tools" unless tool_mappings?
        raise InvalidConfigurationError, "Tools configuration file (#{file}) commands must contain mappings" unless command_mappings?

        validate_names
        validate_characters
        validate_settings
        validate_single_values
        validate_switches
        validate_text_settings
        validate_file_commands
        require_review_commands
      end

      # YAML reads some names as something other than text, such as `1` or `yes`
      def validate_names
        names = configuration.keys.grep_v(Symbol)
        return if names.empty?

        raise InvalidConfigurationError, "A tool's name in `#{file}` is read as #{names.first.inspect}, not as text. Put the name in quotes"
      end

      # A command can't contain one
      def validate_characters
        invalid = configuration.find { |entry| null_character?(entry) }
        return unless invalid

        raise InvalidConfigurationError, "'#{invalid[0].to_s.delete("\0")}' has a null character in its settings in `#{file}`"
      end

      def null_character?(value)
        value.is_a?(Enumerable) ? value.to_a.any? { |item| null_character?(item) } : value.to_s.include?("\0")
      end

      def validate_settings
        SETTING_TYPES.each do |setting, types|
          require_setting(setting, setting == :flags ? 'a mapping or a list' : 'a mapping') { |tool| types.include?(tool[setting].class) }
        end
        require_setting(:tags, 'a list') { |tool| !tool[:tags].is_a?(Hash) }
        require_setting(:max_exit_status, 'a number') { |tool| max_exit_status(tool).is_a?(Numeric) }
      end

      def validate_single_values
        require_setting(:env, 'a mapping of single values') { |tool| !nested?(tool[:env]) }
        require_setting(:flags, 'a mapping or a list of single values') { |tool| !nested?(tool[:flags]) }
        require_setting(:env, 'a mapping of variable names, such as `rails_env`,') { |tool| variable_names?(tool[:env]) }
      end

      # `disabled` is the older name for `skip_in_batch`, and is ignored when a tool has both
      def validate_switches
        require_setting(:required, 'true or false') { |tool| [true, false].include?(tool.fetch(:required, false)) }
        require_setting(:skip_in_batch, 'true or false') { |tool| switch?(tool[:skip_in_batch]) }
        require_setting(:disabled, 'true or false') { |tool| tool.key?(:skip_in_batch) || switch?(tool[:disabled]) }
      end

      def validate_text_settings
        TEXT_SETTINGS.each do |group, settings|
          settings.each do |setting|
            require_setting("#{group}.#{setting}", 'text') { |tool| [::String, NilClass, FalseClass].include?(tool.dig(group, setting).class) }
          end
        end
      end

      def validate_file_commands
        FILE_COMMANDS.each do |setting|
          require_setting("files.#{setting}", 'a command') { |tool| !tool.dig(:files, setting) || command?(tool.dig(:files, setting)) }
        end
      end

      def require_setting(setting, expected)
        invalid = configuration.find { |_key, tool| !yield(tool) }
        return unless invalid

        raise InvalidConfigurationError, "The '#{setting}' setting for '#{invalid[0]}' isn't #{expected} in `#{file}`"
      end

      def switch?(value) = !Tool::Settings.switch(value).nil?
      def nested?(value) = (value.is_a?(Hash) ? value.values : Array(value)).any?(Enumerable)
      def variable_names?(value) = !value.is_a?(Hash) || value.keys.all? { |name| name.to_s.match?(VARIABLE_NAME) }

      def tool_mappings? = configuration.is_a?(Hash) && configuration.values.all?(Hash)

      def command_mappings?
        configuration.values.all? { |tool| !tool.key?(:commands) || tool[:commands].is_a?(Hash) }
      end

      def max_exit_status(tool) = tool.fetch(:commands, {}).fetch(:max_exit_status, 0)

      def review_command?(tool) = command?(tool.dig(:commands, :review))
      def command?(value) = value.is_a?(::String) && !value.strip.empty?

      def require_review_commands
        return if review_commands_present?

        missing = configuration.find { |_key, tool| !review_command?(tool) }
        raise MissingReviewCommandError, "'#{missing[0]}' does not have a 'review' command under 'commands' in `#{file}`"
      end

      def configuration_hash
        @configuration_hash ||= Psych.safe_load_file(@file, symbolize_names: true)
      rescue Errno::ENOENT
        raise MissingConfigurationError, "Tools configuration file couldn't be found at `#{file}`"
      rescue SystemCallError => e
        raise InvalidConfigurationError, "Tools configuration file (#{file}) couldn't be read: #{e.message}"
      rescue Psych::DisallowedClass, Psych::BadAlias => e
        raise InvalidConfigurationError, "Tools configuration file (#{file}) uses unsupported YAML: #{e.message}"
      rescue Psych::SyntaxError => e
        raise InvalidConfigurationError, "Tools configuration file (#{file}) has a syntax error: #{e.message}"
      rescue ArgumentError => e # Psych opens the file as UTF-8, which Ruby refuses for UTF-16
        raise InvalidConfigurationError, "Tools configuration file (#{file}) has to be saved as UTF-8: #{e.message}"
      end
    end
  end
end
