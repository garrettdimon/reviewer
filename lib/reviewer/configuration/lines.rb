# frozen_string_literal: true

require 'yaml'

module Reviewer
  class Configuration
    # Finds the line of a tool or setting in `.reviewer.yml`
    class Lines
      # @param text [String] YAML that has already loaded without an error
      #
      # @return [Lines]
      def initialize(text)
        @root = Psych.parse(text).root
      end

      # @param path [Array<String, Symbol>] the tool, then the setting and the group it's in
      #
      # @return [Integer, nil] the line of the deepest part that's in the file
      def find(path)
        node = @root
        path.reduce(nil) do |line, name|
          key, node = entry(node, name)
          break line unless key

          key.start_line + 1
        end
      end

      # @param problems [Array<Problem>] problems, which are given their lines
      #
      # @return [Array<Problem>] the same ones, in the order of the file
      def in_order(problems)
        problems.each { |problem| problem.line = find(problem.path) }
                .sort_by.with_index { |problem, index| [problem.line.to_i, index] }
      end

      # Finds names used more than once in the same place. YAML only keeps the last one. What's inside a
      # merge (`<<`) is left out, because settings outside it can replace it.
      #
      # @return [Array<Array<String>>] the path of each one
      def repeated(node = @root, path = [])
        entries_in(node).group_by { |key, _value| key.to_ruby }.except('<<').flat_map do |name, entries|
          here = [*path, name]
          (entries.size > 1 ? [here] : []) + repeated(entries.last.last, here)
        end
      end

      private

      # YAML uses the last of several entries with the same name. Names that are text were loaded as symbols.
      def entry(node, name)
        name = name.to_s if name.is_a?(Symbol)
        entries_in(node).reverse.find { |key, _value| key.to_ruby == name }
      end

      def entries_in(node) = node.is_a?(Psych::Nodes::Mapping) ? node.children.each_slice(2).to_a : []
    end
  end
end
