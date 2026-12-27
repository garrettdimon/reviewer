# frozen_string_literal: true

require_relative 'cli_project'

# Runs `rvw` in a copy of this process, which has already loaded Reviewer. That takes a fraction of the time that
# starting Ruby does, so a test can try hundreds of combinations. `CLIProject` runs the real executables.
module ForkedCLI
  include CLIProject

  private

  def rvw(directory, *arguments)
    output, errors = %w[output errors].map { |name| File.join(directory, ".#{name}") }
    pid = fork do
      redirect(output, errors)
      exit!(exit_status_of { review_in(directory, arguments) })
    end
    status = Process.wait2(pid).last
    CLIProject::CLIRun.new(File.read(output), File.read(errors), status.exitstatus)
  end

  # A test in another thread can have replaced `$stdout`, so this starts from the originals
  # rubocop:disable Style/GlobalStdStream
  def redirect(output, errors)
    $stdin = STDIN.reopen(File::NULL)
    $stdout = STDOUT.reopen(output, 'w')
    $stderr = STDERR.reopen(errors, 'w')
  end
  # rubocop:enable Style/GlobalStdStream

  # Reviewer decides where its files are when it's loaded, so they're set again for this directory
  def review_in(directory, arguments)
    Dir.chdir(directory)
    ENV.update(CLIProject::GIT_ENVIRONMENT)
    ARGV.replace(arguments)
    Reviewer.reset!
    Reviewer.configure do |config|
      config.file = Pathname(directory).join('.reviewer.yml')
      config.history_file = Pathname(directory).join('.reviewer_history.yml')
    end
    Reviewer.review
  end

  def exit_status_of
    yield
    0
  rescue SystemExit => e
    e.status
  rescue Exception => e # rubocop:disable Lint/RescueException -- as Ruby does when a program crashes
    warn e.full_message
    1
  ensure
    $stdout.flush
    $stderr.flush
  end
end
