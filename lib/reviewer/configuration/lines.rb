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
        @root = (Psych.parse(text) || nil)&.root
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

      # Finds names used more than once in the same place. YAML only keeps the last one.
      #
      # @return [Array<Array(Array, Integer)>] the path and last line of each one
      def repeated(node = @root, path = [])
        own_entries(node).group_by { |key, _value| key.to_ruby }.flat_map do |name, entries|
          key, value = entries.last
          here = [*path, name]
          (entries.size > 1 ? [[here, key.start_line + 1]] : []) + repeated(value, here)
        end
      end

      private

      # YAML uses the last of several entries with the same name. Names that are text were loaded as symbols.
      def entry(node, name)
        name = name.to_s if name.is_a?(Symbol)
        entries_in(node).reverse.find { |key, _value| key.to_ruby == name }
      end

      # Merged entries count as if they were written where the `<<` is
      def entries_in(node)
        pairs(node).flat_map { |key, value| merge?(key) ? merged(value) : [[key, value]] }
      end

      def merged(value)
        value.is_a?(Psych::Nodes::Sequence) ? value.children.reverse.flat_map { |item| entries_in(item) } : entries_in(value)
      end

      def own_entries(node) = pairs(node).reject { |key, _value| merge?(key) }
      def pairs(node) = node.is_a?(Psych::Nodes::Mapping) ? node.children.each_slice(2).to_a : []
      def merge?(key) = key.is_a?(Psych::Nodes::Scalar) && key.value == '<<'
    end
  end
end
