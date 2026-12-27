# frozen_string_literal: true

require_relative 'cli_project'

# Runs `rvw` in a fraction of the time that starting Ruby takes, so a test can try hundreds of combinations.
# `CLIProject` runs the real executables.
module QuickCLI
  include CLIProject

  SERVER = [RbConfig.ruby, "-I#{File.expand_path('../../lib', __dir__)}", File.expand_path('run_server.rb', __dir__)].freeze

  def teardown
    @server&.close
    super
  end

  private

  def rvw(directory, *arguments)
    @server ||= IO.popen([CLIProject::GIT_ENVIRONMENT, *SERVER], 'r+')
    @server.puts JSON.generate([directory, arguments])
    exit_status = Integer(@server.gets)
    CLIProject::CLIRun.new(*%w[.output .errors].map { |name| File.read(File.join(directory, name)) }, exit_status)
  end
end
