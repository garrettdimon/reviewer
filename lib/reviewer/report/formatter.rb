# frozen_string_literal: true

module Reviewer
  class Report
    # Formats the tools that ran for `--format summary`: one line each, then what any failure printed.
    # `Report::Closing` follows with everything that didn't run and the result.
    class Formatter
      include Output::Formatting

      attr_reader :report, :output

      # Creates a formatter for displaying a report
      # @param report [Report] the report to format
      # @param output [Output] the output handler for console display
      #
      # @return [Formatter] a formatter instance
      def initialize(report, output: Output.new)
        @report = report
        @output = output
      end

      # Prints the tools that ran, then the details of any failure
      #
      # @return [void]
      def print
        executed = report.results.select(&:executed?)
        name_width = executed.map { |result| result.tool_name.length }.max

        executed.each { |result| print_tool_line(result, name_width) }
        executed.select(&:failed?).each { |result| print_failure(result) }
      end

      private

      def print_tool_line(result, name_width)
        printer = output.printer
        success = result.success?
        detail = result.detail_summary

        printer.print(status_style(success), "#{status_mark(success)} #{result.tool_name.ljust(name_width)}")
        printer.print(:muted, "    #{format_duration(result.duration).rjust(6)}")
        printer.print(:muted, "   #{detail}") if detail
        output.newline
      end

      def print_failure(result)
        output.newline
        output.printer.puts(:failure, "#{result.tool_name}:")
        print_tool_output(result)
      end
    end
  end
end
