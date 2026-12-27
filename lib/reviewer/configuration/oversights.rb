# frozen_string_literal: true

require 'did_you_mean'

require_relative 'lines'
require_relative 'problem'
require_relative 'problems'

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
      # @param text [String] the YAML they came from
      #
      # @return [Oversights]
      def initialize(configuration, text:)
        @configuration = configuration
        @lines = Lines.new(text)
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
        lines.repeated.map { |path, line| oversight(path, 'is in the file more than once. Only this one is used', line: line) }
      end

      def oversight(path, reason, line: nil)
        Problem.new(path: path, line: line).tap { |problem| problem.description = "#{problem.subject} #{reason}" }
      end

      def unknown(name, tool)
        SETTINGS.flat_map do |group, known|
          settings = group ? tool[group].to_h : tool
          settings.except(*known).map do |setting, value|
            advice = suggestion(name, group, setting, value)
            oversight([name, group, setting].compact, ["isn't a setting, so it's ignored", advice].compact.join('. '))
          end
        end
      end

      # A place that the value suits is suggested first, because following the advice shouldn't cause an error
      def suggestion(name, group, setting, value)
        similar = similar_to(setting, group)
        places = places_for(setting, value)
        return "Did you mean `#{similar}`?" if similar && (places.empty? || suits?(group, similar, value))
        return if places.empty?

        "It goes #{places.map { |place| place ? "under `#{place}`" : "directly under '#{Problem.readable(name)}'" }.join(' or ')}"
      end

      # @return [Array<Symbol, nil>] where a setting with this name exists, only those its value suits if there are any
      def places_for(setting, value)
        places = SETTINGS.keys.select { |place| SETTINGS[place].include?(Problem.readable(setting).to_sym) }
        fitting = places.select { |place| suits?(place, setting, value) }
        fitting.any? ? fitting : places
      end

      def similar_to(setting, group)
        known = SETTINGS[group] + (group ? [] : SYNONYMS.keys)
        similar = DidYouMean::SpellChecker.new(dictionary: known).correct(Problem.readable(setting)).first&.to_sym
        SYNONYMS.fetch(similar, similar)
      end

      def suits?(group, setting, value)
        path = [group, setting.to_sym].compact
        Problems::RULES.select { |rule| rule.path == path }.all? { |rule| rule.valid.call(value) }
      end

      def unusable(name, tool)
        [
          (oversight([name, :files, :map_to_tests], "isn't one Reviewer knows, so it's ignored. Use `minitest` or `rspec`") unless framework?(tool)),
          summary_oversight(name, tool[:summary].to_h.values_at(:pattern, :label))
        ].compact
      end

      def summary_oversight(name, (pattern, label))
        return oversight([name, :summary, :pattern], 'is ignored without a `label`') if pattern && !label
        return oversight([name, :summary, :label], 'is ignored without a `pattern`') if label && !pattern

        oversight([name, :summary, :pattern], "isn't a valid regular expression, so it's ignored") unless pattern?(pattern)
      end

      def framework?(tool)
        framework = tool.dig(:files, :map_to_tests)
        !framework || framework.strip.empty? || Tool::TestFileMapper.new(framework).supported?
      end

      # Ruby's own warnings about a pattern would print it
      def pattern?(pattern)
        verbose = $VERBOSE
        $VERBOSE = nil
        Regexp.new(pattern.to_s)
      rescue RegexpError
        false
      ensure
        $VERBOSE = verbose
      end
    end
  end
end
