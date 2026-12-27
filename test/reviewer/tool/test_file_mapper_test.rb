# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Tool
    class TestFileMapperTest < Minitest::Test
      def test_recognizes_minitest_framework
        mapper = TestFileMapper.new(:minitest)
        assert mapper.supported?
      end

      def test_recognizes_rspec_framework
        mapper = TestFileMapper.new(:rspec)
        assert mapper.supported?
      end

      def test_returns_unsupported_for_unknown_framework
        mapper = TestFileMapper.new(:unknown)
        refute mapper.supported?
      end

      def test_returns_unsupported_for_nil_framework
        mapper = TestFileMapper.new(nil)
        refute mapper.supported?
      end

      def test_maps_app_model_to_test_for_minitest
        mapper = TestFileMapper.new(:minitest)

        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('test/models')
            FileUtils.touch('test/models/user_test.rb')

            result = mapper.map(['app/models/user.rb'])
            assert_equal ['test/models/user_test.rb'], result
          end
        end
      end

      def test_maps_lib_file_to_spec_for_rspec
        mapper = TestFileMapper.new(:rspec)

        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('spec/reviewer')
            FileUtils.touch('spec/reviewer/tool_spec.rb')

            result = mapper.map(['lib/reviewer/tool.rb'])
            assert_equal ['spec/reviewer/tool_spec.rb'], result
          end
        end
      end

      def test_finds_tests_in_a_folder_that_keeps_the_source_folder
        { minitest: %w[test _test.rb], rspec: %w[spec _spec.rb] }.each do |framework, (folder, suffix)|
          Dir.mktmpdir do |dir|
            Dir.chdir(dir) do
              FileUtils.mkdir_p(["#{folder}/lib/csv", "#{folder}/models"])
              tests = %W[#{folder}/lib/csv/safe#{suffix} #{folder}/models/user#{suffix}]
              FileUtils.touch(tests)

              assert_equal tests, TestFileMapper.new(framework).map(%w[lib/csv/safe.rb app/models/user.rb])
            end
          end
        end
      end

      def test_a_source_folder_named_like_the_test_folder_keeps_its_place
        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('test/test')
            FileUtils.touch('test/test/helper_test.rb')

            assert_equal %w[test/test/helper_test.rb], TestFileMapper.new(:minitest).map(%w[lib/test/helper.rb])
          end
        end
      end

      def test_runs_both_tests_when_a_file_could_have_either
        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('test/lib')
            FileUtils.touch(%w[test/clock_test.rb test/lib/clock_test.rb])

            assert_equal %w[test/clock_test.rb test/lib/clock_test.rb], TestFileMapper.new(:minitest).map(%w[lib/clock.rb])
          end
        end
      end

      def test_passes_through_existing_test_files_unchanged
        mapper = TestFileMapper.new(:minitest)

        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('test/models')
            FileUtils.touch('test/models/user_test.rb')

            result = mapper.map(['test/models/user_test.rb'])
            assert_equal ['test/models/user_test.rb'], result
          end
        end
      end

      def test_a_source_file_named_like_a_test_runs_its_own_test
        { minitest: %w[app/models/ab_test.rb test/models/ab_test_test.rb], rspec: %w[lib/product_spec.rb spec/lib/product_spec_spec.rb] }
          .each do |framework, (source, test)|
          in_project(source, test) do
            mapper = TestFileMapper.new(framework)

            assert_equal [test], mapper.map([source])
            assert_equal [test], mapper.map([File.expand_path(source)])
            assert_equal [test], mapper.map([test])
          end
        end
      end

      def test_a_test_beside_the_code_it_covers_runs_itself
        tests = %w[app/components/button_test.rb lib/engine/test/engine_test.rb]

        in_project(*tests) { assert_equal tests, TestFileMapper.new(:minitest).map(tests) }
      end

      def test_returns_empty_for_nonexistent_test_file
        mapper = TestFileMapper.new(:minitest)

        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            result = mapper.map(['app/models/user.rb'])
            assert_empty result
          end
        end
      end

      def test_handles_file_without_app_or_lib_prefix
        mapper = TestFileMapper.new(:minitest)

        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('test')
            FileUtils.touch('test/standalone_test.rb')

            result = mapper.map(['standalone.rb'])
            assert_equal ['test/standalone_test.rb'], result
          end
        end
      end

      def test_a_name_that_starts_like_the_test_folder_still_maps_into_it
        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('test/testing')
            FileUtils.touch(%w[test/testing_test.rb test/testing/clock_test.rb])

            assert_equal %w[test/testing_test.rb test/testing/clock_test.rb],
                         TestFileMapper.new(:minitest).map(%w[testing.rb testing/clock.rb])
          end
        end
      end

      def test_returns_files_unchanged_for_unsupported_framework
        mapper = TestFileMapper.new(:unknown)
        files = ['app/models/user.rb', 'lib/tool.rb']

        result = mapper.map(files)
        assert_equal files, result
      end

      def test_deduplicates_mapped_files
        mapper = TestFileMapper.new(:minitest)

        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            FileUtils.mkdir_p('test/models')
            FileUtils.touch('test/models/user_test.rb')

            result = mapper.map(['app/models/user.rb', 'app/models/user.rb'])
            assert_equal ['test/models/user_test.rb'], result
          end
        end
      end

      def test_handles_string_framework_name
        mapper = TestFileMapper.new('minitest')
        assert mapper.supported?
      end

      def test_excludes_non_ruby_files
        mapper = TestFileMapper.new(:minitest)

        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            result = mapper.map(['app/assets/application.js'])
            assert_empty result
          end
        end
      end

      private

      def in_project(*files)
        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            files.each do |file|
              FileUtils.mkdir_p(File.dirname(file))
              FileUtils.touch(file)
            end
            yield
          end
        end
      end
    end
  end
end
