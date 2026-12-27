# frozen_string_literal: true

module Reviewer
  class Tool
    # Maps source files to their corresponding test files based on framework conventions.
    class TestFileMapper
      FRAMEWORKS = {
        minitest: { dir: 'test', suffix: '_test.rb' },
        rspec: { dir: 'spec', suffix: '_spec.rb' }
      }.freeze

      SOURCE_DIR = %r{\A(?:app|lib)/}

      # Creates a mapper for the specified test framework
      # @param framework [Symbol, String, nil] the test framework (:minitest or :rspec)
      #
      # @return [TestFileMapper] a mapper instance for the framework
      def initialize(framework)
        @framework = framework&.to_sym
      end

      # Maps source files to their corresponding test files
      # @param files [Array<String>] source files to map
      #
      # @return [Array<String>] mapped test files (only those that exist on disk)
      def map(files)
        return files unless supported?

        files.flat_map { |file| map_file(file) }.uniq
      end

      # Checks if the framework is supported for mapping
      #
      # @return [Boolean] true if the framework is :minitest or :rspec
      def supported?
        @framework && FRAMEWORKS.key?(@framework)
      end

      private

      def map_file(file)
        return [file] if test_file?(file)

        source_to_tests(ProjectPath.relative(file)).select { |path| File.exist?(path) }
      end

      def test_file?(file)
        file.end_with?(config[:suffix])
      end

      # The test folder can leave out the source folder, as in test/user_test.rb for lib/user.rb, or keep it,
      # as in test/lib/user_test.rb. When a project has both, either could cover the file.
      def source_to_tests(file)
        return [] unless file.end_with?('.rb')

        root = "#{config[:dir]}/"
        test = file.sub(/\.rb\z/, config[:suffix])
        return [test] if test.start_with?(root)

        [test.sub(SOURCE_DIR, ''), test].map { |path| "#{root}#{path}" }
      end

      def config
        FRAMEWORKS[@framework]
      end
    end
  end
end
