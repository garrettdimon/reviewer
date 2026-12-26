# frozen_string_literal: true

module Reviewer
  class Tool
    # Resolves which files a tool should process by mapping and filtering.
    class FileResolver
      # Creates a FileResolver for a tool's settings
      # @param settings [Tool::Settings] the tool's settings containing file configuration
      #
      # @return [FileResolver] a resolver instance for the tool
      def initialize(settings)
        @settings = settings
      end

      # Resolves input files by mapping source files to test files (if configured), filtering by
      # the tool's file pattern, and omitting paths that do not exist
      # @param files [Array<String>] the input files to resolve
      #
      # @return [Array<String>] files after mapping and filtering
      def resolve(files)
        return files unless settings.supports_files?

        resolved = map(files)
        resolved = filter(resolved) if pattern
        resolved.select { |file| File.exist?(file) }
      end

      private

      attr_reader :settings

      def map(files)
        mapper = settings.map_to_tests
        return files unless mapper

        TestFileMapper.new(mapper).map(files)
      end

      def filter(files)
        files.select do |file|
          candidate = pattern.include?('/') ? ProjectPath.relative(file) : File.basename(file)
          File.fnmatch(pattern, candidate, File::FNM_PATHNAME | File::FNM_EXTGLOB)
        end
      end

      def pattern
        settings.files_pattern
      end
    end
  end
end
