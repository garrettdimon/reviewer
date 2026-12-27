# frozen_string_literal: true

module Reviewer
  class History
    # Why the history file couldn't be used, and how to fix it. Leaves out the file's contents.
    class Problem
      attr_reader :file, :error
      private :file, :error

      # @param file [Pathname, String] the history file
      # @param error [StandardError] what using it raised
      #
      # @return [Problem]
      def initialize(file, error)
        @file = file
        @error = error
      end

      # What went wrong
      #
      # @return [String] the file's name and the cause
      def to_s = "Can't use #{File.basename(file)}: #{cause}"

      # What to do about it
      #
      # @return [String] an instruction without a capital or a period, to be part of a sentence
      def fix
        return 'delete it' unless system_error?
        return 'make it and its folder readable and writable' if permission?

        'fix that'
      end

      private

      def cause = system_error? ? error.class.new.message : "it's damaged"
      def system_error? = error.is_a?(SystemCallError)

      def permission?
        [Errno::EACCES, Errno::EPERM, Errno::EROFS].any? { |type| error.is_a?(type) }
      end
    end
  end
end
