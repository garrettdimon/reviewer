# frozen_string_literal: true

require_relative 'tool/conversions'
require_relative 'tool/failure_record'
require_relative 'tool/file_resolver'
require_relative 'tool/retry'
require_relative 'tool/settings'
require_relative 'tool/test_file_mapper'
require_relative 'tool/timing'

module Reviewer
  # Provides an instance of a specific tool for accessing its settings and run history
  class Tool
    extend Forwardable
    include Comparable

    SIX_HOURS_IN_SECONDS = Timing::SIX_HOURS_IN_SECONDS

    attr_reader :settings

    def_delegators :@settings,
                   :key,
                   :name,
                   :hash,
                   :description,
                   :tags,
                   :commands,
                   :links,
                   :enabled?,
                   :disabled?,
                   :skip_in_batch?,
                   :required?,
                   :max_exit_status,
                   :supports_files?

    # Returns the tool's key as a symbol
    # @return [Symbol] the tool's unique identifier
    def to_sym = key

    # Returns the tool's name as a string
    # @return [String] the tool's display name
    def to_s = name

    # Create an instance of a tool
    # @param tool_key [Symbol] the key to the tool from the configuration file
    # @param config [Hash] the tool's configuration hash
    # @param history [History] the history store for timing and state persistence
    #
    # @return [Tool] an instance of tool for accessing settings information and facts about the tool
    def initialize(tool_key, config:, history:)
      @settings = Settings.new(tool_key, config: config)
      @history = history
      @timing = Timing.new(history, key)
    end

    # For determining if the tool should run its preparation command. It will only be run if
    # the tool has a preparation command and it hasn't been run in the last 6 hours
    #
    # @return [Boolean] true if the tool has a configured `prepare` command that hasn't been run in
    #   the last 6 hours
    def prepare? = preparable? && stale?

    # Determines whether a tool has a specific command type configured
    # @param command_type [Symbol] one of the available command types defined in Command::TYPES
    #
    # @return [String, false, nil] the command, which capabilities shows, or a falsy value if it's blank or
    #   isn't configured
    def command?(command_type)
      command = commands.fetch(command_type, false)
      command && command.strip.empty? ? false : command
    end

    # Determines if the tool can run a `install` command
    #
    # @return [Boolean] true if there is a non-blank `install` command configured
    def installable? = command?(:install)

    # Returns the install command string for this tool
    #
    # @return [String, nil] the install command or nil if not configured
    def install_command
      commands[:install]
    end

    # Determines if the tool can run a `prepare` command
    #
    # @return [Boolean] true if there is a non-blank `prepare` command configured
    def preparable? = command?(:prepare)

    # Determines if the tool can run a `review` command
    #
    # @return [Boolean] true if there is a non-blank `review` command configured
    def reviewable? = command?(:review)

    # Determines if the tool can run a `format` command
    #
    # @return [Boolean] true if there is a non-blank `format` command configured
    def formattable? = command?(:format)

    # Whether this tool matches any of the given tags and is eligible for batch runs
    #
    # @param tag_list [Array<String, Symbol>] tags to match against
    # @return [Boolean] true if the tool is batch-eligible and shares at least one tag
    def matches_tags?(tag_list)
      !skip_in_batch? && tag_list.intersect?(tags)
    end

    def_delegators :@timing,
                   :last_prepared_at,
                   :last_prepared_at=,
                   :average_time,
                   :get_timing,
                   :record_timing

    # Determines whether the `prepare` command was run recently enough
    #
    # @return [Boolean] true if a prepare command exists, a timestamp exists, and it was run more
    #   than six hours ago
    def stale?
      return false unless preparable?

      @timing.stale?
    end

    # Convenience method for determining if a tool has a configured install link
    #
    # @return [Boolean] true if there is an `install` key under links and the value isn't blank
    def install_link? = links.key?(:install) && !!links[:install]

    # Returns the text for the install link if available
    #
    # @return [String, nil] the link if it exists, nil otherwise
    def install_link = install_link? ? links.fetch(:install) : nil

    # Returns how to install this tool, preferring a command over a link and ignoring blank ones
    #
    # @return [String, nil] the install command or link, or nil if neither is configured
    def install_hint
      [(install_command if installable?), install_link].find { |hint| !hint.to_s.strip.empty? }
    end

    # Determines if two tools are equal
    # @param other [Tool] the tool to compare to the current instance
    #
    # @return [Boolean] true if the settings match
    def eql?(other)
      settings == other.settings
    end
    alias :== eql?

    # What this tool's failures leave to check
    #
    # @return [FailureRecord] the record kept across runs
    def failure_record = @failure_record ||= FailureRecord.new(@history, key)

    # Records an executed review result into history.
    # Results for other command types and results that did not execute leave review history intact.
    # @param result [Runner::Result] the result of running this tool
    # @param seed [Integer, nil] the seed the command was given
    # @param started [Boolean] false when the command couldn't be started, so it checked nothing
    # @param began_at [Float] when the run of this tool began, in seconds since the epoch
    #
    # @return [void]
    def record_run(result, seed: nil, started: true, began_at: Time.now.to_f)
      return unless result.executed? && result.command_type == :review

      failure_record.save(result, seed: seed, started: started, began_at: began_at)
    end

    # Resolves which files this tool should process
    # @param files [Array<String>] the input files to resolve
    #
    # @return [Array<String>] files after mapping and filtering
    def resolve_files(files)
      file_resolver.resolve(files)
    end

    # Finds the source files this tool has no test for
    # @param files [Array<String>] the requested files
    #
    # @return [Array<String>, nil] the files, or nil when the tool doesn't look for tests
    def files_without_tests(files) = file_resolver.without_tests(files)

    private

    def file_resolver
      @file_resolver ||= FileResolver.new(settings)
    end
  end
end
