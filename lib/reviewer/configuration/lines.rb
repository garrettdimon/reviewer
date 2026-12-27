# frozen_string_literal: true

require 'yaml'

module Reviewer
  class Configuration
    # Finds the line of a tool or setting in `.reviewer.yml`
    class Lines
      # @param file [Pathname, String] the path to a file that has already loaded without an error
      #
      # @return [Lines]
      def initialize(file)
        @root = Psych.parse_file(file.to_s)&.root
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
        entries_in(node).group_by { |key, _value| key.to_ruby }.flat_map do |name, entries|
          key, value = entries.last
          here = [*path, name]
          (entries.size > 1 ? [[here, key.start_line + 1]] : []) + repeated(value, here)
        end
      end

      private

      # YAML uses the last of several entries with the same name
      def entry(node, name) = entries_in(node).reverse.find { |key, _| name_of(key) == name.to_s }

      # A merged entry could be the one that's used instead, so its mapping has none
      def entries_in(node)
        return [] unless node.is_a?(Psych::Nodes::Mapping)

        entries = node.children.each_slice(2).to_a
        entries.any? { |key, _| name_of(key) == '<<' } ? [] : entries
      end

      def name_of(key) = key.to_ruby.to_s
    end
  end
end
