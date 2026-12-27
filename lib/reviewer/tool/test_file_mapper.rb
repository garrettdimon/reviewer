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

      # Finds the source files that have no test
      # @param files [Array<String>] the files to check
      #
      # @return [Array<String>] the existing Ruby files under `app` or `lib` that map to nothing
      def without_tests(files)
        files.select { |file| source_file?(file) && map_file(file).empty? }
      end

      # Checks if the framework is supported for mapping
      #
      # @return [Boolean] true if the framework is :minitest or :rspec
      def supported?
        @framework && FRAMEWORKS.key?(@framework)
      end

      private

      # A source file can be named like a test, as in app/models/ab_test.rb. A test can also sit beside the
      # code it covers, so that name counts as a test only when the file has no test of its own.
      def map_file(file)
        path = ProjectPath.relative(file)
        return [file] if test_file?(file) && !path.match?(SOURCE_DIR)

        tests = source_to_tests(path).select { |test| File.exist?(test) }
        tests.empty? && test_file?(file) ? [file] : tests
      end

      def source_file?(file)
        file.end_with?('.rb') && ProjectPath.relative(file).match?(SOURCE_DIR) && File.file?(file)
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
