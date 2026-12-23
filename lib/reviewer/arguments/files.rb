# frozen_string_literal: true

require 'open3'

require_relative 'files/branched_files'
require_relative 'files/git_error'

module Reviewer
  class Arguments
    # Generates a Ruby-friendly list (Array) of files to run the command against from the provided
    # command line arguments
    class Files
      attr_reader :provided, :keywords

      alias raw provided

      # Generates an instance of files from the provided arguments
      # @param provided [Array<String>] file arguments provided
      #   directly via the -f or --files flag on the command line
      # @param keywords [Array<String>] reserved keywords that can potentially
      #   be translated to a list of files (e.g. 'staged', 'modified')
      # @param output [Output] the console output handler
      # @param on_git_error [Proc, nil] also called with the message when Git can't list the files
      #
      # @example Using the `-f` flag: `rvw -f ./file.rb`
      #   reviewer = Reviewer::Arguments::Files.new(provided: ['./file.rb'], keywords: [])
      #   reviewer.to_a # => ['./file.rb']
      # @example Using the `--files` flag: `rvw --files ./file.rb,./directory/file.rb
      #   reviewer = Reviewer::Arguments::Files.new(provided: ['./file.rb','./directory/file.rb'], keywords: [])
      #   reviewer.to_a # => ['./file.rb','./directory/file.rb']
      #
      # @return [self]
      def initialize(provided: [], keywords: [], output: Output.new, on_git_error: nil)
        @provided = Array(provided)
        @keywords = Array(keywords)
        @output = output
        @on_git_error = on_git_error
        @git_error = nil
      end

      # Provides the full list of file/path values derived from the command-line arguments
      #
      # @return [Array<String>] full collection of the file arguments as a string
      def to_a = file_list

      # Provides the full list of file/path values derived from the command-line arguments
      #
      # @return [String] comma-separated string of the derived file values
      def to_s = to_a.join(',')

      # Summary of the state of the file arguments
      #
      # @return [Hash<Symbol, Array<String>>] summarizes all of the resulting file values
      def to_h
        {
          provided: provided.sort,
          from_keywords: from_keywords
        }
      end
      alias inspect to_h

      # Why `branched` couldn't select files. `branched` never substitutes another ref, so the
      # caller reports this instead of reviewing nothing.
      #
      # @return [BranchedFiles::Missing, nil] why the files couldn't be selected, or nil when they
      #   were or `branched` wasn't requested
      def missing_base
        branched_files.missing if keywords.include?('branched')
      end

      # The first Git failure while listing files. Part of what was asked for is unknown, so the
      # caller reports this instead of reviewing whatever was left.
      #
      # @return [GitError, nil] why Git couldn't list the files, or nil when it did
      def git_error
        file_list
        @git_error
      end

      private

      # Combines the sorted list of unique files/paths by merging the explicitly-provided file
      #   arguments as well as those that were translated from any relevant keyword arguments.
      #
      # @return [Array] full list of files/paths passed via command-line including those extracted
      #   as a result of a keyword argument like `staged`
      def file_list
        @file_list ||= [
          *provided,
          *from_keywords
        ].compact.sort.uniq
      end

      # Converts relevant keywords to the list of files they implicitly represent.
      #
      # @return [Array<String>] list of files/paths translated from any keyword arguments that
      #   represent a list of files
      def from_keywords
        return [] unless keywords.any?

        keywords.map do |keyword|
          method_name = keyword.to_sym
          next unless respond_to?(method_name, true)

          send(method_name)
        end.flatten.compact.uniq
      end

      def staged
        git_files(%w[diff --staged --name-only])
      end

      def unstaged
        git_files(%w[diff --name-only])
      end

      def modified
        git_files(%w[diff --name-only HEAD])
      end

      def untracked
        git_files(%w[ls-files --others --exclude-standard])
      end

      def branched = branched_files.files

      def branched_files = @branched_files ||= BranchedFiles.new

      # Executes a git command and returns the output as an array of file paths. Git escapes
      # non-ASCII paths unless `core.quotePath` is off, and its output is read as UTF-8 like any
      # other command output so the paths match the real files regardless of locale.
      # @param options [Array<String>] the git command options
      #
      # @return [Array<String>] the output lines from the command, or none when it failed
      def git_files(options)
        stdout, stderr, status = Open3.capture3('git', '-c', 'core.quotePath=false', '--no-pager', *options)
        return Shell::Result.decode(stdout).split("\n").reject(&:empty?) if status.success?

        record_git_error(GitError.from(stderr))
      rescue SystemCallError => e
        record_git_error(GitError.not_started(e))
      end

      def record_git_error(error)
        @on_git_error&.call(error.to_a.join(': '))
        @git_error ||= error
        []
      end
    end
  end
end
