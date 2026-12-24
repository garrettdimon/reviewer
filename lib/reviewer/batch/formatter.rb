# frozen_string_literal: true

module Reviewer
  class Batch
    # Display logic for batch execution: which tools will run and on which files
    class Formatter
      attr_reader :output, :printer
      private :output, :printer

      # Creates a formatter for batch execution display
      # @param output [Output] the console output handler
      #
      # @return [Formatter]
      def initialize(output)
        @output = output
        @printer = output.printer
      end

      # Displays a preview of which tools will run and their target files
      # @param entries [Array<Hash>] each with :name and :files keys
      #
      # @return [void]
      def run_summary(entries)
        return if entries.empty?

        entries.each { |entry| print_run_entry(entry) }
        output.newline
      end

      private

      def print_run_entry(entry)
        printer.puts(:muted, entry[:name])
        entry[:files].each { |file| printer.puts(:muted, "  #{file}") }
      end
    end
  end
end
