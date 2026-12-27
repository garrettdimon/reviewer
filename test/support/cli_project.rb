# frozen_string_literal: true

require 'open3'
require 'rbconfig'
require 'timeout'
require 'tmpdir'

# Runs the real executables in a throwaway project, for behavior that depends on the shell
#
# Most of each test is spent waiting for a command, so these classes run their tests side by side.
# One that stubs `Open3` can't, because every run here goes through it.
module CLIProject
  EXE_DIRECTORY = File.expand_path('../../exe', __dir__)

  GIT_ENVIRONMENT = { 'GIT_CONFIG_GLOBAL' => File::NULL, 'GIT_CONFIG_NOSYSTEM' => '1' }.freeze

  CLIRun = Struct.new(:stdout, :stderr, :exit_status) do
    def json = JSON.parse(stdout)
    def last_line = stdout.lines.last.to_s.chomp
  end

  private

  # Yields a temporary project directory
  # @param config [String, nil] the contents of `.reviewer.yml`, or nil to leave it out
  # @param files [Hash{String => String}] other files to create; those in `bin/` are executable
  def with_project(config, files: {})
    Dir.mktmpdir do |directory|
      File.write(File.join(directory, '.reviewer.yml'), config) if config
      files.each { |path, contents| write_project_file(directory, path, contents) }
      yield directory
    end
  end

  def write_project_file(directory, path, contents)
    target = File.join(directory, path)
    FileUtils.mkdir_p(File.dirname(target))
    File.write(target, contents)
    File.chmod(0o755, target) if path.start_with?('bin/')
  end

  # Yields a project that's a new Git repository, without the developer's own Git settings
  def with_repository(config, files: {})
    with_project(config, files: files) do |directory|
      system(GIT_ENVIRONMENT, 'git', 'init', '--quiet', directory, exception: true)
      yield directory
    end
  end

  # Removes the time a run took, which differs every time
  def without_time(text) = text.gsub(/ \(\d+\.\ds\)$/, '')

  def rvw(directory, *, **) = run_executable('rvw', directory, *, **)
  def fmt(directory, *, **) = run_executable('fmt', directory, *, **)

  def run_executable(name, directory, *, env: {})
    stdout, stderr, status = Open3.capture3(*executable(name, *, env: env), chdir: directory, stdin_data: '')
    CLIRun.new(stdout.dup.force_encoding(Encoding::UTF_8), stderr, status.exitstatus)
  end

  # What launches an executable, for tests that start one themselves
  def executable(name, *arguments, env: {})
    [GIT_ENVIRONMENT.merge(env), RbConfig.ruby, File.join(EXE_DIRECTORY, name), *arguments]
  end

  # Waits for a file that a running command creates
  def wait_for(path)
    Timeout.timeout(30) { sleep 0.05 until File.exist?(path) }
  end
end
