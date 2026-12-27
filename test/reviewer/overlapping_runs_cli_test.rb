# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  # Two runs can overlap in one project. The one that finishes last may have started first, so its pass
  # says nothing about what the newer one found.
  class OverlappingRunsCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    # Passes when it started while `slow` existed, but only once `finish` does. Fails otherwise.
    CHECK = <<~SH
      #!/bin/sh
      [ -f slow ] || exit 1
      touch waiting
      until [ -f finish ]; do sleep 0.05; done
    SH

    def test_an_older_run_that_passes_last_keeps_the_newer_failure
      with_project("check:\n  commands:\n    review: bin/check\n", files: { 'bin/check' => CHECK, 'slow' => '' }) do |directory|
        assert_equal [0, 1], overlapping_runs(directory).map(&:exit_status)
        assert_equal 1, rvw(directory, 'failed').exit_status
      end
    end

    private

    # The older run finishes last
    def overlapping_runs(directory)
      older = Thread.new { rvw(directory, '--json') }
      wait_for(File.join(directory, 'waiting'))
      File.delete(File.join(directory, 'slow'))
      newer = rvw(directory, '--json')
      FileUtils.touch(File.join(directory, 'finish'))

      [older.value, newer]
    end
  end
end
