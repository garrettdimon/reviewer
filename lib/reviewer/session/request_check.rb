# frozen_string_literal: true

module Reviewer
  class Session
    # Settles whether a request can be honored before any command runs, including `prepare`.
    class RequestCheck
      attr_reader :command_type, :arguments, :history
      private :command_type, :arguments, :history

      # @param command_type [Symbol] the requested command (:review or :format)
      # @param arguments [Arguments] the parsed command-line arguments
      # @param history [History] what earlier runs recorded, which `failed` depends on
      #
      # @return [RequestCheck]
      def initialize(command_type, arguments:, history:)
        @command_type = command_type
        @history = history
        @arguments = arguments
      end

      # The first problem with the request
      #
      # @return [UsageError, nil] what's wrong, or nil when the request can be honored
      def error
        return usage_error('missing_files', Session::Formatter::MISSING_FILES_MESSAGE) if arguments.invalid_files_option?
        return usage_error('missing_tags', Session::Formatter::MISSING_TAGS_MESSAGE) if arguments.invalid_tags_option?
        return unrecognized_selectors_error if unrecognized_selectors.any?

        unlisted_files_error(arguments.files) || history_error
      end

      private

      # A failure could be missing from a file that can't be read or saved, so a retry could pass
      # without checking it
      def history_error
        problem = history.find_problem if arguments.keywords.failed?
        usage_error('history_error', problem.to_s, "To retry failures, #{problem.fix}, then run the review that failed again") if problem
      end

      def usage_error(code, problem, fix = nil) = UsageError.new(code: code, problem: problem, fix: fix)

      def unlisted_files_error(files)
        missing = files.missing_base
        return usage_error('missing_base', missing.problem, missing.fix) if missing

        failure = files.git_error
        usage_error('git_error', failure.problem, failure.fix) if failure
      end

      # A name Reviewer does not recognize stops the run. Resolving it to the full
      # batch means reporting success for checks the caller never asked for, and
      # attributing that success to a tool that never ran.
      def unrecognized_selectors_error
        UsageError.new(
          code: 'unrecognized_selector',
          problem: "Unrecognized: #{unrecognized_selectors.join(', ')}",
          suggestions: suggestions,
          hint: unrecognized_selector_hint
        )
      end

      def unrecognized_selector_hint
        return "Pass files with -f: #{command_with_files}" if only_file_paths?

        Session::Formatter::BRANCHED_HINT if arguments.files.keywords.include?('branched')
      end

      def only_file_paths?
        unrecognized_tags.empty? && unrecognized_selectors.all? { |name| File.file?(name) && !name.include?(',') }
      end

      # The same selection with the paths moved to `-f`. Output options are left for the caller to add back.
      def command_with_files
        program = command_type == :format ? 'fmt' : 'rvw'
        files = arguments.files.provided + unrecognized_selectors

        [program, *recognized_selectors, option('-t', arguments.tags.raw), option('-f', files)].compact.join(' ')
      end

      def recognized_selectors
        (arguments.keywords.provided - unrecognized_selectors).map { |name| Shellwords.escape(name) }
      end

      def option(flag, values) = ("#{flag} #{Shellwords.escape(values.join(','))}" if values.any?)

      # Positional selectors and `-t` values are the same request spelled two ways,
      # so an unknown name has to fail the same either way. Keywords already track
      # their own unrecognized set; tags are only checked against the configured
      # vocabulary, since `-t` accepts nothing else.
      def unrecognized_selectors
        @unrecognized_selectors ||= (arguments.keywords.unrecognized + unrecognized_tags).uniq.sort
      end

      def unrecognized_tags
        configured = arguments.keywords.configured_tags

        arguments.tags.raw.map(&:to_s).reject { |tag| configured.include?(tag) }
      end

      def suggestions
        checker = DidYouMean::SpellChecker.new(dictionary: arguments.keywords.possible)

        unrecognized_selectors.to_h { |name| [name, checker.correct(name).first] }.compact
      end
    end
  end
end
