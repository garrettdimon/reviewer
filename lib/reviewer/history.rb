# frozen_string_literal: true

require 'date'

require_relative 'history/problem'
require_relative 'history/store'

module Reviewer
  # Provides an interface to a local storage resource for persisting data across runs. For example,
  # it enables remembering when `prepare` commands were run for reviews so they can be run less
  # frequently and thus improve performance, and which tools failed so `failed` can retry them.
  #
  # The file is a convenience, so a file that can't be read or saved never raises. Reading then
  # returns nothing, saving does nothing, and `problem` says why.
  class History
    # What reading, parsing and saving the file can raise. Anything else is a bug in Reviewer.
    UNUSABLE = [PStore::Error, Psych::Exception, SystemCallError, IOError].freeze

    PATHS = ->(value) { value.is_a?(Array) && value.all? { |path| path.is_a?(String) && !path.include?("\0") } }
    PATHS_OR_EVERYTHING = ->(value) { value == :everything || PATHS.call(value) }
    private_constant :PATHS, :PATHS_OR_EVERYTHING

    # Checks for the values Reviewer saves, since the file can be edited or damaged. The seed becomes
    # part of a shell command, so nothing but a whole number is accepted.
    VALID = {
      last_status: ->(value) { %i[passed failed].include?(value) },
      last_failed_files: PATHS,
      recorded_files: PATHS,
      last_requested: PATHS_OR_EVERYTHING,
      outstanding: PATHS_OR_EVERYTHING,
      last_seed: ->(value) { value.is_a?(Integer) },
      last_began_at: ->(value) { value.is_a?(Numeric) },
      last_prepared_at: ->(value) { value.is_a?(String) && (value.empty? || date?(value)) }
    }.freeze

    def self.date?(value)
      DateTime.parse(value)
      true
    rescue ArgumentError
      false
    end
    private_class_method :date?

    VALID_TIMING = ->(value) { value.is_a?(Array) && value.all?(Numeric) }

    attr_reader :file

    # @!attribute [r] problem
    #   @return [Problem, nil] why some of the file couldn't be used, or nil when all of it could
    attr_reader :problem

    # Creates an instance of a YAML::Store-backed history file
    # @param file [Pathname] the history file to store data
    #
    # @return [History]
    def initialize(file:)
      @file = file
    end

    # The store behind the file, created on first use because that raises when it can't be read
    #
    # @return [Store] a store that replaces the file only once the new one is complete, so a
    #   save that's cut short can't mix old and new results
    def store
      @store ||= Store.new(real_file).tap { |store| store.ultra_safe = true }
    end

    # Saves a value to a given location in the history
    # @param group [Symbol] the first-level key to use for saving the value--frequently a tool name
    # @param attribute [Symbol] the second-level key to use for retrieving the value
    # @param value [Primitive] any value that can be cleanly stored in YAML
    #
    # @return [void]
    def set(group, attribute, value) = update(group, attribute => value)

    # Saves several values for one group in one step, so either all of them are saved or none are.
    # Damaged values are dropped.
    # @param group [Symbol] the first-level key to use for saving the values
    # @param values [Hash] the values to save by their second-level key
    # @yield [Hash] what's saved now, to decide the values from it in the same step
    #
    # @return [void]
    def update(group, values = nil)
      transaction do
        saved = valid_entry(group)
        store[group] = saved.merge(values || yield(saved))
      end
    end

    # Retrieves a stored value from the history file
    # @param group [Symbol] the first-level key to use for retrieving the value
    # @param attribute [Symbol] the second-level key to use for retrieving the value
    #
    # @return [Primitive, nil] the stored value, or nil when it's missing or damaged
    def get(group, attribute)
      read(group)[attribute]
    end

    # Retrieves everything stored for one group
    # @param group [Symbol] the first-level key to use for retrieving the values
    #
    # @return [Hash] the stored values by their second-level key, without any damaged ones
    def read(group) = transaction(read_only: true) { valid_entry(group) } || {}

    # Looks for a reason a recorded failure could be missing or couldn't be updated
    #
    # @return [Problem, nil] the reason, or nil when the whole file can be read and saved
    def find_problem
      transaction(read_only: true) do
        tools = store.keys
        tools.each { |tool| valid_entry(tool) }
      end
      note_problem(Errno::EACCES.new) unless problem || writable?
      problem
    end

    # Removes the existing history file.
    #
    # @return [void]
    def clear
      return unless File.exist?(file)

      FileUtils.rm(file)
    end

    private

    def transaction(read_only: false, &)
      raise Errno::EACCES if File.exist?(file) && !File.readable?(file)

      store.transaction(read_only, &)
    rescue *UNUSABLE => e
      note_problem(e)
    end

    # Only the first is kept, because one fix usually settles the rest
    def note_problem(error)
      @problem ||= Problem.new(file, error)
      nil
    end

    def entry(group)
      found = store[group] || {}
      raise PStore::Error, 'Not a mapping' unless found.is_a?(Hash)

      found
    end

    def valid_entry(group)
      saved, damaged = entry(group).partition { |attribute, value| valid?(attribute, value) }.map(&:to_h)
      note_problem(PStore::Error.new) if damaged.any?
      saved
    end

    def valid?(attribute, value)
      validator = attribute.is_a?(String) ? VALID_TIMING : VALID[attribute]
      value.nil? || validator.nil? || validator.call(value)
    end

    # Saving replaces the file, which needs its folder too
    def writable?
      File.writable?(File.dirname(real_file)) && (!File.exist?(file) || File.writable?(file))
    end

    # Where a link leads, so saving replaces that file and not the link
    def real_file = @real_file ||= File.realdirpath(file)
  end
end
