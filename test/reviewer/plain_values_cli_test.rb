# frozen_string_literal: true

require 'test_helper'
require 'support/cli_project'

module Reviewer
  # What a real tool receives from `env` and `flags`. `ShellReadingTest` covers every special character.
  class PlainValuesCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    VALUE = %q(it's "$HOME" | *.rb; \d $(echo no) #1)
    SHOW = "#!/usr/bin/env ruby\nrequire 'json'\nputs JSON.generate([ENV.fetch('OPTS'), *ARGV])\n"

    def test_a_tool_gets_each_value_as_written
      assert_received [VALUE, '--name', VALUE], { 'name' => VALUE }
      assert_received [VALUE, "--name=#{VALUE}", '-q'], ["name=#{VALUE}", 'q']
    end

    def test_the_seed_is_replaced_inside_a_quoted_value
      with_project(config({ 'name' => 'a b $SEED' }), files: { 'bin/show' => SHOW }) do |directory|
        assert_match(/\Aa b \d+\z/, received(directory).last)
      end
    end

    private

    def assert_received(expected, flags)
      with_project(config(flags), files: { 'bin/show' => SHOW }) do |directory|
        assert_equal expected, received(directory)
      end
    end

    def config(flags)
      YAML.dump('show' => { 'commands' => { 'review' => 'bin/show' }, 'env' => { 'opts' => VALUE }, 'flags' => flags })
    end

    def received(directory) = JSON.parse(rvw(directory, '--json').json.dig('tools', 0, 'stdout'))
  end
end
