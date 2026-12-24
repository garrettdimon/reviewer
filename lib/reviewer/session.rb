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
    # @return [Integer] 0 when the run passed, 1 when a tool failed, 2 for a usage error
    def review
      run_tools(:review)
    end

    # Runs the format command for the current set of tools
    #
    # @return [Integer] 0 when the run passed, 1 when a tool failed, 2 for a usage error
    def format
      run_tools(:format)
    end

    private

    def arguments = context.arguments
    def output = context.output

    def run_tools(command_type)
      error = RequestCheck.new(arguments).error
      return reject(error) if error

      ending = EarlyEnding.new(command_type, context: context, tools: tools)
      return end_early(ending) if ending.message

      json_output? ? run_json(command_type, ending.current_tools) : run_text(command_type, ending.current_tools)
    end

    def reject(error)
      formatter.usage_error(error, json: json_output? || arguments.capabilities?)
      USAGE_ERROR
    end

    def end_early(ending)
      if json_output?
        puts JSON.pretty_generate(Report.empty(message: ending.message))
      else
        formatter.early_ending(ending)
      end
      0
    end

    def run_json(command_type, current_tools)
      strategy = runner_strategy(current_tools)
      report = Batch.new(command_type, current_tools, strategy: strategy, context: context).run
      puts JSON.pretty_generate(report.to_h(request: arguments.request))
      report.exit_code
    end

    def run_text(command_type, current_tools)
      show_run_summary(current_tools, command_type)

      strategy = runner_strategy(current_tools)
      report = Batch.new(command_type, current_tools, strategy: strategy, context: context).run
      display_text_report(report)
      show_missing_tools(report, current_tools, strategy)

      report.exit_code
    end

    def json_output?
      arguments.format == :json
    end

    def display_text_report(report)
      return Report::Formatter.new(report, output: output).print if arguments.format == :summary
      return batch_formatter.not_run_tools(report.results.select(&:not_run?)) unless report.success?

      batch_formatter.summary(report.results.count(&:executed?), report.duration)
    end

    def show_missing_tools(report, current_tools, strategy)
      return unless report.missing?

      # Passthrough already showed everything the command printed
      show_output = strategy != Runner::Strategies::Passthrough
      batch_formatter.missing_tools(report.missing_tools, tools: current_tools, show_output: show_output)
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
