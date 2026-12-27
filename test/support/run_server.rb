# frozen_string_literal: true

# Loads Reviewer once, then runs `rvw` in a copy of itself for each request. A copy starts much faster than Ruby
# does. The copies are made here because this process has one thread. Copying one with others, such as the tests
# running side by side, can freeze the copy.
#
# Each request is a line of JSON: the directory, the files for the output and errors, and the arguments. The answer is
# the exit status.

require 'json'
require 'reviewer'

def review_in(directory, output, errors, arguments)
  $stdin.reopen(File::NULL)
  $stdout.reopen(output, 'w')
  $stderr.reopen(errors, 'w')
  Dir.chdir(directory)
  ARGV.replace(arguments)
  Reviewer.configure do |config|
    config.file = Pathname(directory).join('.reviewer.yml')
    config.history_file = Pathname(directory).join('.reviewer_history.yml')
  end
  Reviewer.review
end

$stdin.set_encoding(Encoding::UTF_8) # File names arrive as UTF-8, whatever the locale
$stdin.each_line do |line|
  pid = fork { review_in(*JSON.parse(line)) }
  puts Process.wait2(pid).last.exitstatus
  $stdout.flush
end
