# frozen_string_literal: true

module Reviewer
  class Tool
    # Remembers what a tool's failures leave to check, across runs. It keeps two things apart:
    #
    # - What's outstanding: everything that has to pass before the failure is over. It grows with each
    #   failure, and only one run that covers all of it clears it, since files can fail only together.
    # - The latest failure: what that run was asked to check, the files its output named, and its seed.
    #
    # Runs can overlap, so a pass clears only failures from runs that began before it did.
    class FailureRecord
      # Stands for a run that wasn't limited to files
      EVERYTHING = :everything

      PASSED = { last_status: :passed, last_failed_files: nil, recorded_files: nil, outstanding: nil, last_requested: nil, last_began_at: nil }.freeze
      private_constant :PASSED

      attr_reader :history, :key
      private :history, :key

      # @param history [History] the store for what earlier runs recorded
      # @param key [Symbol] the tool's unique key
      #
      # @return [FailureRecord]
      def initialize(history, key)
        @history = history
        @key = key
      end

      # Whether the tool has a failure that hasn't passed since
      #
      # @return [Boolean] true if a failure is recorded
      def failed? = saved[:last_status] == :failed

      # What has to pass before the failure is over. A failure recorded before 1.3.0 doesn't say what was
      # checked, so it counts as everything.
      #
      # @return [Symbol, Array<String>, nil] EVERYTHING, the files, or nil without a failure
      def outstanding = described(saved, :outstanding)

      # What the latest failure was asked to check
      #
      # @return [Symbol, Array<String>, nil] EVERYTHING, the files, or nil without a failure
      def requested = described(saved, :last_requested)

      # The files the latest failure's output named, without any outside the project
      #
      # @return [Array<String>] the paths, in the same form as the ones it was asked to check
      def files = (saved[:last_failed_files] || []).map { |file| ProjectPath.argument(file) }.reject { |file| file.start_with?('../') }

      # The seed the latest failure used
      #
      # @return [Integer, nil] the seed, or nil when its command doesn't use one
      def seed = saved[:last_seed]

      # Records a review that ran
      # @param result [Runner::Result] the passed or failed result
      # @param seed [Integer, nil] the seed the command was given
      # @param started [Boolean] false when the command couldn't be started, so it checked nothing
      # @param began_at [Float] when the run of this tool began, in seconds since the epoch
      #
      # @return [void]
      def save(result, seed: nil, started: true, began_at: Time.now.to_f)
        checked = checked_by(result)
        @saved = nil

        history.update(key) do |current|
          before = described(current, :outstanding)
          newest = newest_failure(current)
          next covers?(checked, before) && began_at >= newest ? PASSED : {} if result.success?

          failure = { outstanding: combine(checked, before), last_began_at: [began_at, newest].max }
          started || before.nil? ? failure.merge(latest(result, checked, (seed if started))) : failure
        end
      end

      private

      # Read once, so another run that changes the file can't change what this one retries partway
      def saved = @saved ||= history.read(key)

      def checked_by(result) = result.files&.map { |file| ProjectPath.argument(file) } || EVERYTHING

      # 1.2.0 replaces the files a failure named and knows nothing of the newer entries. When the files
      # don't match their copy, those entries describe an older failure.
      def described(entry, attribute)
        return unless entry[:last_status] == :failed

        (entry[attribute] if entry[:last_failed_files] == entry[:recorded_files]) || EVERYTHING
      end

      # When the newest run that failed began. A time still to come means the clock was changed, and
      # would otherwise keep the failure until then.
      def newest_failure(current)
        time = current[:last_began_at]
        time && time <= Time.now.to_f ? time : 0
      end

      def latest(result, checked, seed)
        named = Runner::FailedFiles.new(result.stdout, result.stderr).to_a
        named = nil if named.empty? # 1.2.0 saves an empty list

        {
          last_status: :failed,
          last_failed_files: named,
          recorded_files: named.dup, # YAML would save one list used twice as a reference, which isn't read back
          last_requested: checked.dup,
          **(seed ? { last_seed: seed } : {})
        }
      end

      def covers?(checked, before)
        before.nil? || checked == EVERYTHING || (before != EVERYTHING && (before - checked).empty?)
      end

      # Keeps the latest order, since some failures depend on it
      def combine(checked, before)
        return checked if before.nil?

        [checked, before].include?(EVERYTHING) ? EVERYTHING : checked | before
      end
    end
  end
end
