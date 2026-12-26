# frozen_string_literal: true

module Reviewer
  class Tool
    # Decides which files `failed` gives a tool. Everything that builds a retry asks this, so what's
    # announced, run and recorded always agree.
    class Retry
      attr_reader :tool, :record
      private :tool, :record

      # @param tool [Tool] the tool to retry
      #
      # @return [Retry]
      def initialize(tool)
        @tool = tool
        @record = tool.failure_record
      end

      # The files for each run of the command that the retry needs
      # @param type [Symbol] the command type
      #
      # @return [Array<Array<String>>] one or two lists of files, where an empty one is a full run
      def steps(type) = type == :format ? [formats] : reviews

      private

      # The files for each review the retry needs. The files the failure named come first, to keep a retry
      # that still fails quick. If they pass, everything outstanding has to pass too.
      def reviews
        return [outstanding] if named.empty? || covers_outstanding?

        [named, outstanding]
      end

      # The files to format, which come only from the latest failure. Formatting changes files, so unlike a
      # review it never widens past them: files that are gone leave nothing to format.
      def formats
        return within_request if within_request.any? || !record.requested.is_a?(Array)

        record.requested
      end

      def named = @named ||= tool.resolve_files(within_request)

      # The files the failure's output named, without any it wasn't asked to check, such as in a backtrace
      def within_request
        return [] unless tool.supports_files?
        return record.files unless record.requested.is_a?(Array)

        record.files.select { |file| record.requested.any? { |path| within?(path, file) } }
      end

      def within?(path, file) = path == file || path == '.' || file.start_with?("#{path.chomp('/')}/")

      def outstanding
        @outstanding ||= checkable?(record.outstanding) ? record.outstanding : []
      end

      # A file that's gone or no longer matches can't show that it passes, so everything is checked
      def checkable?(files)
        files.is_a?(Array) && tool.supports_files? && (files - tool.resolve_files(files)).empty?
      end

      def covers_outstanding?
        outstanding.any? && (outstanding - named).empty?
      end
    end
  end
end
