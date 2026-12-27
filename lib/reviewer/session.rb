# frozen_string_literal: true

require_relative 'session/early_ending'
require_relative 'session/formatter'
require_relative 'session/request_check'
require_relative 'session/usage_error'

module Reviewer
  # Run lifecycle with full dependency injection.
  # Owns the review/format lifecycle that was previously in Reviewer module methods.
  class Session
    # Exit status for a usage error -- the caller asked for something Reviewer
    # cannot honour. Distinct from a tool failure so the two can be told apart.
    USAGE_ERROR = 2

    attr_reader :context, :tools
    private :context, :tools

    # Creates a session with all dependencies injected
    # @param context [Context] the shared runtime dependencies (arguments, output, history)
    # @param tools [Tools] the collection of configured tools
    #
    # @return [Session]
    def initialize(context:, tools:)
      @context = context
      @tools = tools
      context.arguments.keywords.tools = tools
    end

    # Runs the review command for the current set of tools
    #
    # @return [Integer] 0 when the run passed, 1 when a tool failed, 2 for a usage error, 3 when a
    #   required tool is missing
    def review
      run_tools(:review)
    end

    # Runs the format command for the current set of tools
    #
    # @return [Integer] 0 when the run passed, 1 when a tool failed, 2 for a usage error, 3 when a
    #   required tool is missing
    def format
      run_tools(:format)
    end

    private

    def arguments = context.arguments
    def output = context.output

    def run_tools(command_type)
      error = RequestCheck.new(command_type, arguments: arguments, history: context.history).error
      return reject(error) if error

      ending = EarlyEnding.new(command_type, context: context, tools: tools)
      return end_early(ending) if ending.message

      json_output? ? run_json(command_type, ending.current_tools) : run_text(command_type, ending.current_tools)
    end

    def reject(error)
      error.warnings = tools.warnings
      formatter.usage_error(error, json: json_output? || arguments.capabilities?)
      USAGE_ERROR
    end

    def end_early(ending)
      if json_output?
        puts JSON.pretty_generate(Report.empty(message: ending.message, warnings: tools.warnings))
      else
        formatter.early_ending(ending)
      end
      0
    end

    def run_json(command_type, current_tools)
      report = run_batch(command_type, current_tools, runner_strategy(current_tools))
      request = arguments.request
      request[:without_tests] = report.without_tests if report.without_tests.any?
      request[:not_files] = report.not_files if report.not_files.any?
      puts JSON.pretty_generate(report.to_h(request: request))
      report.exit_code
    end

    def run_text(command_type, current_tools)
      show_run_summary(current_tools, command_type)

      strategy = runner_strategy(current_tools)
      report = run_batch(command_type, current_tools, strategy)
      Report::Formatter.new(report, output: output).print if arguments.format == :summary
      show_closing(report, strategy)

      report.exit_code
    end

    # Checks the requested paths first, because a tool can remove a file. Warns after the run, because
    # saving its results can fail too, and before the result, which is last.
    def run_batch(command_type, current_tools, strategy)
      not_files = arguments.files.not_files
      without_tests = command_type == :review ? files_without_tests(current_tools) : []
      Batch.new(command_type, current_tools, strategy: strategy, context: context).run.tap do |report|
        report.record_notices(not_files: not_files, without_tests: without_tests, warnings: tools.warnings)
        formatter.history_problem(context.history.problem)
      end
    end

    # One test tool can cover what another doesn't, so these are the files that none of them has a test for
    def files_without_tests(current_tools)
      current_tools.filter_map { |tool| tool.files_without_tests(arguments.files.to_a) }.reduce(:&) || []
    end

    def json_output?
      arguments.format == :json
    end

    # Passthrough already showed everything a missing tool's command printed
    def show_closing(report, strategy)
      show_output = strategy != Runner::Strategies::Passthrough
      Report::Closing.new(report, output: output, show_output: show_output).print
    end

    def show_run_summary(current_tools, command_type)
      return unless arguments.keywords.provided.any?

      entries = build_run_summary(current_tools, command_type)
      return if entries.size <= 1 && entries.none? { |entry| entry[:files].any? }

      batch_formatter.run_summary(entries)
    end

    def build_run_summary(current_tools, command_type)
      current_tools.filter_map do |tool|
        Command.new(tool, command_type, context: context).run_summary
      end
    end

    def runner_strategy(current_tools)
      arguments.runner_strategy(multiple_tools: current_tools.size > 1)
    end

    def formatter = @formatter ||= Session::Formatter.new(output)

    def batch_formatter
      Batch::Formatter.new(output)
    end
  end
end
