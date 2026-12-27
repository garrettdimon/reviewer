# frozen_string_literal: true

require 'test_helper'
require 'pty'
require_relative '../support/cli_project'

module Reviewer
  # A failure prints below what's already on the screen, including the checks that passed before it
  class KeptScreenCLITest < Minitest::Test
    include CLIProject

    CONFIG = <<~YAML
      lint:
        name: Lint
        commands:
          review: 'true'
      tests:
        name: Tests
        commands:
          review: echo broken; false
    YAML

    # Moving the cursor to a position, or erasing any part of the screen beyond the current line
    SCREEN_CODES = /\e\[[\d;]*[HJf]|\ec/

    def test_a_failure_leaves_everything_on_the_screen
      with_project(CONFIG) do |directory|
        output = on_a_terminal(directory)

        refute_match SCREEN_CODES, output
        assert_match(/Lint.*Success.*Tests.*Failure.*Exit Status 1.*broken.*✗ Tests failed, 1 tool passed/m, output)
      end
    end

    private

    def on_a_terminal(directory)
      output = +''
      PTY.spawn(*executable('rvw'), chdir: directory) do |terminal, _, pid|
        loop { output << terminal.readpartial(4096) }
      rescue EOFError, Errno::EIO # Linux raises EIO when the command ends
        Process.wait(pid)
      end
      output.force_encoding(Encoding::UTF_8)
    end
  end
end
