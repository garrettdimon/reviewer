# frozen_string_literal: true

require 'test_helper'
require_relative '../support/cli_project'

module Reviewer
  class InterruptCLITest < Minitest::Test
    include CLIProject

    parallelize_me!

    CONFIG = "tests:\n  commands:\n    review: touch started; sleep 30\n"

    def test_control_c_ends_the_run_without_a_backtrace
      [[], ['--json']].each do |arguments|
        with_project(CONFIG) do |directory|
          output, exit_status = interrupt(directory, *arguments)

          assert_equal 130, exit_status, arguments.inspect
          assert_match(/^Interrupted$/, output)
          refute_match(/\.rb:\d+/, output)
        end
      end
    end

    private

    # Interrupts the whole process group, as a terminal does
    def interrupt(directory, *)
      reader, writer = IO.pipe
      run = Process.spawn(*executable('rvw', *), chdir: directory, pgroup: true, %i[out err] => writer)
      writer.close
      wait_for(File.join(directory, 'started'))
      Process.kill('INT', -run)
      _pid, status = Process.wait2(run)
      [reader.read, status.exitstatus]
    ensure
      reader&.close
    end
  end
end
