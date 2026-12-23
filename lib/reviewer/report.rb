# frozen_string_literal: true

require 'json'
require_relative 'report/formatter'

module Reviewer
  # Collects results from multiple tool runs and provides serialization
  class Report
    SCHEMA_VERSION = 1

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
    # @return [Hash] a schema-versioned empty envelope
    def self.empty(message: 'No tools ran')
      {
        schema_version: SCHEMA_VERSION,
        state: 'empty',
        success: true,
        message: message,
        summary: empty_summary,
        tools: []
      }
    end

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

    attr_reader :results, :duration

    def initialize
      @results = []
      @duration = nil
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

    # Whether all executed tools in the report succeeded
    #
    # @return [Boolean] true if all executed results are successful
    def success?
      executed_results.all?(&:success?)
    end

    # The process exit code, derived from the verdict rather than from whatever a
    # tool returned. Forwarding a tool's status meant a tool passing under its
    # `max_exit_status` still exited non-zero, and a tool exiting 2 -- GNU `ls`
    # does, on an unknown option -- was indistinguishable from the usage errors
    # `Session::USAGE_ERROR` reports.
    #
    # @return [Integer] 0 when the run passed, 1 when it did not
    def exit_code = success? ? 0 : 1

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
    def to_h(empty_message: 'No tools ran', request: nil)
      return self.class.empty(message: empty_message) if results.empty?

      {
        schema_version: SCHEMA_VERSION,
        success: success?,
        request: request,
        summary: summary,
        tools: results.map(&:to_h)
      }.compact
    end

    # Converts the report to formatted JSON
    #
    # @return [String] JSON representation of the report
    def to_json(*_args)
      JSON.pretty_generate(to_h)
    end

    private

    # Results for tools that actually executed (passed or failed)
    #
    # @return [Array<Runner::Result>] executed results only
    def executed_results
      results.select(&:executed?)
    end
  end
end
