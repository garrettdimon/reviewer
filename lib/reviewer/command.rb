# frozen_string_literal: true

require_relative 'command/string'

module Reviewer
  # The core funtionality to translate a tool, command type, and verbosity into a runnable command
  class Command
    include Tool::Conversions

    # What a seed replaces. In a file's name, the dollar sign is escaped.
    SEED = /(?<!\\)\$SEED/

    attr_reader :tool, :arguments
    private :arguments

    # @!attribute type
    #   @return [Symbol] the command type (:install, :prepare, :review, :format)
    attr_accessor :type

    # Creates an instance of the Command class to synthesize a command string using the tool,
    # command type, and verbosity.
    # @param tool [Tool, Symbol] a tool or tool key to use to look up the command and options
    # @param type [Symbol] the desired command type (:install, :prepare, :review, :format)
    # @param context [Context] the shared runtime dependencies (arguments, output, history)
    # @param files [Array<String>, nil] the files to use instead of the requested ones, or an empty list
    #   for none
    #
    # @return [Command] the intersection of a tool, command type, and verbosity
    def initialize(tool, type, context:, files: nil)
      @tool = Tool(tool)
      @type = type.to_sym
      @seed = nil
      @requested_files = files
      @arguments = context.arguments
    end

    # The final command string with all of the conditions appled
    #
    # @return [String] the final, valid command string to run
    def string
      @string ||= seed_substitution? ? seeded_string : raw_string
    end
    alias to_s string

    # Generates a seed that can be re-used across runs so that the results are consistent across
    # related runs for tools that would otherwise change the seed automatically every run.
    # Since not all tools will use the seed, there's no need to generate it in the initializer.
    # Instead, it's memoized if it's used.
    #
    # @return [Integer] a random integer to pass to tools that use seeds
    def seed
      @seed ||= (tool.failure_record.seed if arguments.keywords.failed?) || Random.rand(100_000)
    end

    # The seed the command was given, saved with a failure so a retry can use the same one
    #
    # @return [Integer, nil] the seed, or nil for a command that doesn't use one
    def used_seed = (seed if seed_substitution?)

    # The raw command string before any substitutions. For example, since seeds need to remain
    # consistent from one run to the next, they're
    #
    # @return [String] the command string before seed substitution
    def raw_string
      @raw_string ||= String.new(type, tool_settings: tool.settings, files: target_files).to_s # rubocop:disable Lint/RedundantTypeConversion
    end

    # The files this command passes to the tool
    #
    # @return [Array<String>] the paths in the command string, none for a tool that can't accept them
    def files = tool.supports_files? ? target_files : []

    # Gets the list of files to target for this command, resolved by the tool. Decided once: if a `prepare`
    # command removes them all, looking again would leave none and widen the command to the whole project.
    #
    # @return [Array<String>] the list of files from arguments, resolved by tool
    def target_files
      @target_files ||= tool.resolve_files(requested_files)
    end

    # Determines if this command should be skipped for the requested file scope
    #
    # @return [Boolean] true if the tool cannot accept an explicit file scope or no files match it
    def skip? = !skip_reason.nil?

    # Explains why this command should be skipped for the requested file scope
    #
    # @return [Symbol, nil] :does_not_accept_files, :no_matching_files, or nil if it should run
    def skip_reason
      return :does_not_accept_files if requested_files.any? && !tool.supports_files?

      :no_matching_files if requested_files.any? && target_files.empty?
    end

    # What a retry still has to check once this command passes. Decided again, since running it could
    # have changed the files.
    #
    # @return [Array<String>, nil] the files, an empty list for everything, or nil when nothing's left
    def remaining_files = (Tool::Retry.new(tool).steps(type).last if retrying? && retry_steps[1])

    # Returns a summary hash for run display, or nil if this command should be skipped
    #
    # @return [Hash, nil] { name:, files: } or nil if skipped
    def run_summary
      return nil if skip?

      { name: tool.name, files: files }
    end

    private

    # The raw list of files from arguments before resolution.
    # Falls through to what failed when the `failed` keyword is present and no explicit files were
    # provided.
    #
    # @return [Array<String>] files from -f flag, keywords like 'staged', or an earlier failure
    def requested_files
      @requested_files ||= retrying? ? retry_steps.first : explicit_files
    end

    def explicit_files = @explicit_files ||= arguments.files.to_a
    def retrying? = arguments.keywords.failed? && explicit_files.empty?
    def retry_steps = @retry_steps ||= Tool::Retry.new(tool).steps(type)

    # The version of the command with `$SEED` replaced
    #
    # @return [String] the command string with a number in place of `$SEED`
    def seeded_string
      # Update the string with the memoized seed value
      raw_string.gsub(SEED, seed.to_s)
    end

    # Determines if the raw command string has a `$SEED` that needs replacing
    #
    # @return [Boolean] true if the raw command string contains `$SEED`
    def seed_substitution? = raw_string.match?(SEED)
  end
end
