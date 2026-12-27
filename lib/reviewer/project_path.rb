# frozen_string_literal: true

module Reviewer
  # Puts the different ways of typing a file's path into one form, so they all match the same patterns
  module ProjectPath
    # Shortens a path to start from the project's directory. Only the project's directory is looked up
    # on disk, so this works for deleted files and keeps the names of links inside the project.
    # @param path [String] a path from the project's directory, or a full path to somewhere in it
    #
    # @return [String] the path from the project's directory, or the original when it's outside it
    def self.relative(path)
      # Unlike `expand_path`, this leaves a leading `~` alone
      full_path = File.absolute_path(path)
      return path if File.exist?(path) && !File.identical?(path, full_path) # `..` after a link leads elsewhere

      root = Dir.pwd
      return '.' if full_path == root

      root = parents(full_path).find { |parent| File.identical?(parent, root) } unless full_path.start_with?("#{root}/")

      root ? full_path.delete_prefix("#{root}/") : path
    end

    # The same path in a form that's safe to give a tool
    # @param path [String] a path as `relative` accepts it
    #
    # @return [String] the path, with `./` before one that a tool could read as an option
    def self.argument(path) = relative(path).sub(/\A-/, './-')

    # @return [Array<String>] every directory above a path, starting from the top
    def self.parents(full_path) = Pathname(full_path).dirname.descend.map(&:to_s)
    private_class_method :parents
  end
end
