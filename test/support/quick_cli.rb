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

  # Unlike `CLIProject`, this can't set environment variables
  def rvw(directory, *arguments, **nil)
    @server ||= IO.popen([CLIProject::GIT_ENVIRONMENT, *SERVER], 'r+')
    Dir.mktmpdir do |printed|
      files = %w[output errors].map { |name| File.join(printed, name) }
      @server.puts JSON.generate([directory, *files, arguments])
      exit_status = Integer(@server.gets)
      CLIProject::CLIRun.new(*files.map { |file| File.read(file, encoding: Encoding::UTF_8) }, exit_status)
    end
  end
end
