# frozen_string_literal: true

require_relative 'lines'
require_relative 'problem'

module Reviewer
  class Configuration
    # Finds what Reviewer ignores in a file it can use, such as a misspelled setting. The tools still run, because
    # a project can keep names of its own there.
    class Oversights
      # The settings Reviewer reads, by the setting they're under. `env` and `flags` hold a tool's own names, and
      # `links` can hold any.
      SETTINGS = {
        nil => %i[skip_in_batch disabled required name description tags links commands files env flags summary],
        commands: %i[install prepare review format max_exit_status],
        files: %i[review format flag separator pattern map_to_tests],
        summary: %i[pattern label]
      }.freeze

      # Other names for a setting, which its spelling is too far from
      SYNONYMS = { environment: :env, disabled: :skip_in_batch }.freeze

      # @param configuration [Hash] the settings, which have no problems
      # @param file [Pathname, String] the file they came from
      #
      # @return [Oversights]
      def initialize(configuration, file:)
        @configuration = configuration
        @lines = Lines.new(file)
      end

      # @return [Array<Problem>] everything that's ignored, in the order of the file
      def to_a
        (repeated + ignored).sort_by.with_index { |oversight, index| [oversight.line.to_i, index] }
      end

      private

      attr_reader :configuration, :lines

      def ignored
        found = configuration.flat_map { |name, tool| unknown(name, tool) + unusable(name, tool) }
        found.each { |oversight| oversight.line = lines.find(oversight.path) }
      end

      def repeated
        lines.repeated.map do |path, line|
          name, *setting = path
          subject = setting.empty? ? "'#{name}'" : "`#{setting.join('.')}` for '#{name}'"
          Problem.new(path: path, line: line, description: "#{subject} is in the file more than once. Only this one is used")
        end
      end

      def unknown(name, tool)
        SETTINGS.flat_map do |group, known|
          settings = group ? tool[group] : tool
          (settings.to_h.keys - known).map do |setting|
            path = [name, group, setting].compact
            description = "`#{path.drop(1).join('.')}` for '#{name}' isn't a setting, so it's ignored"
            Problem.new(path: path, description: [description, suggestion(name, group, setting)].compact.join('. '))
          end
        end
      end

      def suggestion(name, group, setting)
        similar = similar_to(setting, SETTINGS[group] + (group ? [] : SYNONYMS.keys))
        return "Did you mean `#{SYNONYMS.fetch(similar, similar)}`?" if similar

        elsewhere = SETTINGS.select { |_group, known| known.include?(setting.to_s.to_sym) }.keys
        return if elsewhere.empty?

        "It goes #{elsewhere.map { |place| place ? "under `#{place}`" : "directly under '#{name}'" }.join(' or ')}"
      end

      def similar_to(setting, known) = DidYouMean::SpellChecker.new(dictionary: known).correct(setting.to_s).first&.to_sym

      def unusable(name, tool)
        [
          ([:files, :map_to_tests, "isn't one Reviewer knows, so it's ignored. Use `minitest` or `rspec`"] unless framework?(tool)),
          ([:summary, :pattern, "isn't a valid regular expression, so it's ignored"] unless pattern?(tool))
        ].compact.map do |group, setting, reason|
          Problem.new(path: [name, group, setting], description: "`#{group}.#{setting}` for '#{name}' #{reason}")
        end
      end

      def framework?(tool)
        framework = tool.dig(:files, :map_to_tests)
        !framework || framework.strip.empty? || Tool::TestFileMapper.new(framework).supported?
      end

      def pattern?(tool)
        Regexp.new(tool.dig(:summary, :pattern).to_s)
      rescue RegexpError
        false
      end
    end
  end
end
