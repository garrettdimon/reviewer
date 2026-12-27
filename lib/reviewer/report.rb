# frozen_string_literal: true

require 'json'
require_relative 'report/closing'
require_relative 'report/formatter'

module Reviewer
  # Collects results from multiple tool runs and provides serialization
  class Report
    SCHEMA_VERSION = 1

    NO_TOOLS_RAN = 'No tools ran'

    # Exit status when nothing failed but a required tool isn't installed
    REQUIRED_TOOL_MISSING = 3

    # Builds the zero-valued summary shared by empty and error envelopes.
    # @return [Hash] all result-state counts and duration set to zero
    def self.empty_summary
      {
        total: 0,
        passed: 0,
        failed: 0,
        skipped: 0,
        missing: 0,
        not_run: 0,
        duration: 0
      }
    end

    # Builds an empty report envelope with a context-specific message.
    # @param message [String] why no tool results are present
    # @param warnings [Array<Configuration::Problem>] what's ignored in the configuration
    # @return [Hash] a schema-versioned empty envelope
    def self.empty(message: NO_TOOLS_RAN, warnings: [])
      {
        schema_version: SCHEMA_VERSION,
        state: 'empty',
        success: true,
        message: message,
        summary: empty_summary,
        tools: []
      }.merge(warnings_data(warnings))
    end

    # @param warnings [Array<Configuration::Problem>, nil] what's ignored in the configuration
    # @return [Hash] the field for them, or nothing when there are none
    def self.warnings_data(warnings) = warnings.to_a.any? ? { warnings: warnings.map(&:to_h) } : {}

    # Builds the envelope for a request Reviewer can't honour.
    # @param code [String] the stable identifier for the problem
    # @param message [String] what went wrong
    # @param details [Hash] further fields for the `error` object; nil values are left out
    # @return [Hash] a schema-versioned error envelope
    def self.error(code:, message:, **details)
      {
        schema_version: SCHEMA_VERSION,
        state: 'error',
        error: { code: code, message: message, **details.compact },
        summary: empty_summary,
        tools: []
      }
    end

    attr_reader :results, :duration, :not_files, :without_tests, :warnings

    def initialize
      @results = []
      @duration = nil
      @not_files = []
      @without_tests = []
      @warnings = []
    end

    # Adds a Runner::Result to the collection
    #
    # @param result [Runner::Result] the result to add
    # @return [Array<Runner::Result>] the updated results array
    def add(result)
      @results << result
    end

    # Records the total duration for all tool runs
    #
    # @param seconds [Float] the total elapsed time in seconds
    # @return [Float] the recorded duration
    def record_duration(seconds)
      @duration = seconds
    end

    # Records the requested paths that aren't files, so a passing run can't hide them. A tool can
    # accept a folder, so one that was given to a tool is left out.
    #
    # @param paths [Array<String>] the paths that weren't files when the run started
    # @return [Array<String>] the ones no tool was given
    def record_not_files(paths)
      @not_files = paths - results.flat_map { |result| result.files.to_a }
    end

    # Records what the end of the run points out without changing its result
    #
    # @param not_files [Array<String>] the requested paths that weren't files when the run started
    # @param without_tests [Array<String>] the requested files that no tool has a test for
    # @param warnings [Array<Configuration::Problem>] what's ignored in the configuration
    # @return [void]
    def record_notices(not_files:, without_tests:, warnings:)
      record_not_files(not_files)
      @without_tests = without_tests
      @warnings = warnings
    end

    # The results that failed the run: tools that failed or, when none did, required tools that
    # aren't installed. The verdict, exit code and last line of text all come from these.
    #
    # @return [Array<Runner::Result>] none when the run passed
    def blocking_results
      failed = results.select(&:failed?)
      failed.any? ? failed : results.select(&:required_missing?)
    end

    # Whether every tool that ran passed and no required tool was missing
    #
    # @return [Boolean] true if nothing failed the run
    def success? = blocking_results.empty?

    # The process exit code, derived from the verdict rather than from whatever a
    # tool returned. Forwarding a tool's status meant a tool passing under its
    # `max_exit_status` still exited non-zero, and a tool exiting 2 -- GNU `ls`
    # does, on an unknown option -- was indistinguishable from the usage errors
    # `Session::USAGE_ERROR` reports.
    #
    # @return [Integer] 0 when the run passed, 1 when a tool failed, 3 when none did but a required
    #   tool was missing
    def exit_code
      return 0 if success?

      blocking_results.first.failed? ? 1 : REQUIRED_TOOL_MISSING
    end

    # Returns results for tools whose executables were not found
    #
    # @return [Array<Runner::Result>] missing tool results
    def missing_results
      results.select(&:missing?)
    end

    # Whether any tools were missing
    #
    # @return [Boolean] true if any results are missing
    def missing?
      missing_results.any?
    end

    # Returns data for missing tools (name and key)
    #
    # @return [Array<Runner::Result>] the missing results with tool info
    def missing_tools
      missing_results
    end

    # Counts each result by its explicit state.
    # @return [Hash] result counts and total duration
    def summary
      {
        total: results.size,
        passed: results.count(&:passed?),
        failed: results.count(&:failed?),
        skipped: results.count(&:skipped?),
        missing: results.count(&:missing?),
        not_run: results.count(&:not_run?),
        duration: duration
      }
    end

    # Converts the report to a hash suitable for serialization
    #
    # @param empty_message [String] message used when no results are present
    # @param request [Hash, nil] the selectors and files the caller asked for, omitted when nil
    # @return [Hash] structured hash with summary and tool results
    def to_h(empty_message: NO_TOOLS_RAN, request: nil)
      return self.class.empty(message: empty_message, warnings: warnings) if results.empty?

      {
        schema_version: SCHEMA_VERSION,
        success: success?,
        request: request,
        summary: summary,
        tools: results.map(&:to_h)
      }.compact.merge(self.class.warnings_data(warnings))
    end

    # Converts the report to formatted JSON
    #
    # @return [String] JSON representation of the report
    def to_json(*_args)
      JSON.pretty_generate(to_h)
    end
  end
end
