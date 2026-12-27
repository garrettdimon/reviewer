# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class ProjectPathTest < Minitest::Test
    def test_leaves_a_project_path_alone
      assert_equal 'lib/reviewer.rb', ProjectPath.relative('lib/reviewer.rb')
    end

    def test_shortens_dot_slash_and_full_paths
      assert_equal 'lib/reviewer.rb', ProjectPath.relative('./lib/reviewer.rb')
      assert_equal 'lib/reviewer.rb', ProjectPath.relative(File.join(Dir.pwd, 'lib/reviewer.rb'))
    end

    def test_an_argument_is_never_mistaken_for_an_option
      assert_equal './-v.rb', ProjectPath.argument('./-v.rb')
      assert_equal 'lib/-v.rb', ProjectPath.argument('./lib/-v.rb')
    end

    def test_leaves_a_path_outside_the_project_alone
      assert_equal '/elsewhere/lib/a.rb', ProjectPath.relative('/elsewhere/lib/a.rb')
      assert_equal '../sibling/a.rb', ProjectPath.relative('../sibling/a.rb')
    end

    # Shortening `link/../a.rb` to `a.rb` would name a different file when the link leads elsewhere
    def test_leaves_a_path_alone_when_the_short_one_is_another_file
      in_linked_project do
        FileUtils.mkdir_p('src/sub')
        File.symlink('src/sub', 'shortcut')
        %w[a.rb src/a.rb].each { |path| File.write(path, '') }

        assert_equal 'shortcut/../a.rb', ProjectPath.relative('shortcut/../a.rb')
        assert_equal 'a.rb', ProjectPath.relative('src/../a.rb')
      end
    end

    def test_reads_a_leading_tilde_as_part_of_the_name
      assert_equal '~draft.rb', ProjectPath.relative('./~draft.rb')
    end

    def test_recognizes_the_project_through_a_link_even_when_the_file_and_its_folder_are_gone
      in_linked_project do |link|
        assert_equal 'lib/gone/a.rb', ProjectPath.relative("#{link}/lib/gone/a.rb")
      end
    end

    def test_keeps_the_name_of_a_link_inside_the_project
      in_linked_project do |link|
        File.symlink('/', 'outside')

        assert_equal 'outside/a.rb', ProjectPath.relative('./outside/a.rb')
        assert_equal 'outside/a.rb', ProjectPath.relative("#{link}/outside/a.rb")
      end
    end

    private

    def in_linked_project
      Dir.mktmpdir do |directory|
        project = File.join(directory, 'project')
        link = File.join(directory, 'link')
        Dir.mkdir(project)
        File.symlink(project, link)
        Dir.chdir(project) { yield link }
      end
    end
  end
end
