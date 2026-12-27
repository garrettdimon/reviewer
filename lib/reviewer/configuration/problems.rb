# frozen_string_literal: true

require 'did_you_mean'

require_relative 'lines'
require_relative 'problem'

module Reviewer
  class Configuration
    # Finds everything in the loaded settings that Reviewer can't use. Only what can't be used is refused. A list of
    # flags works, for example, and false leaves a setting out.
    class Problems
      # A setting's group and name, what it has to be, an example, and the check it has to pass
      Rule = Struct.new(:path, :needed, :example, :valid)

      ENV_EXAMPLE = 'env: {rails_env: test}'
      FLAGS_EXAMPLE = 'flags: {format: json}'

      # What a shell accepts as the name of a variable
      VARIABLE_NAME = /\A\s*[a-z_]\w*\s*\z/i

      TEXT = ->(value) { [::String, NilClass, FalseClass].include?(value.class) }
      MAPPING = ->(value) { [Hash, NilClass].include?(value.class) }
      COMMAND = ->(value) { value.is_a?(::String) && !value.strip.empty? }
      SINGLE_VALUES = ->(value) { (value.is_a?(Hash) ? value.values : Array(value)).none?(Enumerable) }
      VARIABLE_NAMES = ->(value) { !value.is_a?(Hash) || value.keys.all? { |name| name.to_s.match?(VARIABLE_NAME) } }
      SWITCH = ->(value) { !Tool::Settings.switch(value).nil? }

      # In the order they're checked. Only the first problem with a setting is reported.
      RULES = [
        Rule.new(%i[commands], 'names and commands', 'commands: {review: rubocop}', ->(value) { value.is_a?(Hash) }),
        Rule.new(%i[env], 'names and values', ENV_EXAMPLE, ->(value) { value == false || MAPPING.call(value) }),
        Rule.new(%i[env], 'names with one value each', ENV_EXAMPLE, SINGLE_VALUES),
        Rule.new(%i[env], 'names a shell accepts, with only letters, numbers and underscores', ENV_EXAMPLE, VARIABLE_NAMES),
        Rule.new(%i[flags], 'names and values, or a list', FLAGS_EXAMPLE, ->(value) { value == false || value.is_a?(Array) || MAPPING.call(value) }),
        Rule.new(%i[flags], 'names with one value each, or a list of single values', FLAGS_EXAMPLE, SINGLE_VALUES),
        Rule.new(%i[files], 'names and values', "files: {pattern: '*.rb'}", MAPPING),
        Rule.new(%i[summary], 'names and values', "summary: {pattern: '(\\d+) offenses', label: offenses}", MAPPING),
        Rule.new(%i[tags], 'a list', 'tags: [ruby, lint]', ->(value) { !value.is_a?(Hash) }),
        Rule.new(%i[required], 'true or false', 'required: true', ->(value) { [true, false].include?(value) }),
        Rule.new(%i[skip_in_batch], 'true or false', 'skip_in_batch: true', SWITCH),
        Rule.new(%i[disabled], 'true or false', 'skip_in_batch: true', SWITCH),
        Rule.new(%i[commands max_exit_status], 'a number', 'max_exit_status: 1', ->(value) { value.is_a?(Numeric) }),
        Rule.new(%i[commands format], 'text', 'format: rubocop --autocorrect', TEXT),
        Rule.new(%i[commands prepare], 'text', 'prepare: bundle exec bundle-audit update', TEXT),
        Rule.new(%i[commands install], 'text', 'install: bundle add rubocop', TEXT),
        Rule.new(%i[files flag], 'text', "flag: '--files'", TEXT),
        Rule.new(%i[files separator], 'text', "separator: ','", TEXT),
        Rule.new(%i[files pattern], 'text', "pattern: '*.rb'", TEXT),
        Rule.new(%i[files map_to_tests], 'text', 'map_to_tests: minitest', TEXT),
        Rule.new(%i[files review], 'a command', 'review: rubocop', ->(value) { !value || COMMAND.call(value) }),
        Rule.new(%i[files format], 'a command', 'format: rubocop --autocorrect', ->(value) { !value || COMMAND.call(value) })
      ].freeze

      KINDS = { ::String => 'text', Array => 'a list', Hash => 'a group of names and values', Integer => 'a number', Float => 'a number' }.freeze

      REVIEW_EXAMPLE = 'commands: {review: rubocop}'

      # @param configuration [Object] what the file loaded as
      # @param text [String] the YAML it came from, to find line numbers in
      #
      # @return [Problems]
      def initialize(configuration, text:)
        @configuration = configuration
        @text = text
      end

      # @return [Array<Problem>] every problem, in the order of the file
      def to_a
        return [not_tools] unless configuration.is_a?(Hash)

        in_file_order(configuration.flat_map { |name, tool| tool_problems(name, tool) })
      end

      private

      attr_reader :configuration, :text

      def in_file_order(found)
        return found if found.empty?

        lines = Lines.new(text)
        found.each { |problem| problem.line = lines.find(problem.path) }
        found.sort_by.with_index { |problem, index| [problem.line.to_i, index] }
      end

      def not_tools
        description = configuration ? "This is #{kind(configuration)}, not tools by name" : 'There are no tools in the file'
        Problem.new(path: [], description: description, example: 'rubocop: {commands: {review: rubocop}}')
      end

      def tool_problems(name, tool)
        return [unreadable_name(name)] unless name.is_a?(Symbol)
        return [wrong_kind([name], tool, 'settings', REVIEW_EXAMPLE)] unless tool.is_a?(Hash)

        (null_characters(name, tool) + broken_rules(name, tool) + missing_review(name, tool)).uniq(&:path)
      end

      # YAML reads some names as something other than text, such as `1` or `yes`
      def unreadable_name(name)
        Problem.new(path: [name], description: "A tool's name is read as #{name.inspect}, not as text. Put the name in quotes")
      end

      # A command can't contain one
      def null_characters(name, tool)
        paths = tool.select { |setting, value| null_character?([setting, value]) }.keys.map { |setting| [name, setting] }
        paths.unshift([name]) if null_character?(name)
        paths.map { |path| Problem.new(path: path).tap { |problem| problem.description = "#{problem.subject} has a null character" } }
      end

      def null_character?(value)
        value.is_a?(Enumerable) ? value.to_a.any? { |item| null_character?(item) } : value.to_s.include?("\0")
      end

      def broken_rules(name, tool)
        RULES.select { |rule| broken?(rule, tool) }.uniq(&:path).map do |rule|
          wrong_kind([name, *rule.path], tool.dig(*rule.path), rule.needed, rule.example)
        end
      end

      # A setting that isn't there is fine, and so is one whose group is reported already.
      # `disabled` is the older name for `skip_in_batch`, and is ignored when a tool has both.
      def broken?(rule, tool)
        *group, setting = rule.path
        settings = group.empty? ? tool : tool[group.first]
        return false unless settings.is_a?(Hash) && settings.key?(setting)
        return false if setting == :disabled && tool.key?(:skip_in_batch)

        !rule.valid.call(settings[setting])
      end

      def wrong_kind(path, value, needed, example)
        Problem.new(path: path, example: example).tap do |problem|
          problem.description = "#{problem.subject} #{verb(value, needed)} #{needed}"
        end
      end

      # Says what was found only when that explains the problem
      def verb(value, needed)
        found = kind(value)
        explained = needed.start_with?(found) || (value.is_a?(Hash) && needed.include?('names'))
        explained ? 'has to be' : "is #{found}, but has to be"
      end

      def kind(value)
        return 'blank' if value.to_s.strip.empty? && !value.is_a?(Enumerable)

        KINDS.fetch(value.class) { [true, false].include?(value) ? value.to_s : 'something else' }
      end

      def missing_review(name, tool)
        commands = tool.fetch(:commands, {})
        return [] if !commands.is_a?(Hash) || COMMAND.call(commands[:review])

        [review_problem(name, tool, commands)]
      end

      def review_problem(name, tool, commands)
        path = [name, :commands, :review]
        return wrong_kind(path, commands[:review], 'a command', 'review: rubocop') if commands.key?(:review)

        tool_name = Problem.readable(name)
        misspelled = commands.keys.find { |key| near_review?(key) }
        return Problem.new(path: [name, :commands, misspelled], description: "'#{tool_name}' needs a `review` command, but has `#{Problem.readable(misspelled)}`. Did you mean `review`?") if misspelled
        return Problem.new(path: [name, :review], description: "`review` for '#{tool_name}' has to be under `commands`", example: REVIEW_EXAMPLE) if tool.key?(:review)

        Problem.new(path: path, description: "'#{tool_name}' needs a `review` command", example: REVIEW_EXAMPLE)
      end

      def near_review?(key) = DidYouMean::SpellChecker.new(dictionary: %w[review]).correct(Problem.readable(key)).any?
    end
  end
end
