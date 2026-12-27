# frozen_string_literal: true

module Reviewer
  # Provides convenient access to subsets of configured tools based on provided arguments,
  # configured tools, their enabled/disabled status, and more.
  class Tools
    include Enumerable

    # Provides an instance to work with for knowing which tools to run in a given context.
    # @param tags [Array] the tags to use to filter tools for a run
    # @param tool_names [Array<String>] the explicitly provided tool names to filter tools for a run
    # @param arguments [Arguments] the parsed CLI arguments
    # @param history [History] the history store for status persistence
    # @param config_file [Pathname, nil] path to the .reviewer.yml configuration file
    #
    # @return [Reviewer::Tools] collection of tools based on the current run context
    def initialize(tags: nil, tool_names: nil, arguments: nil, history: nil, config_file: nil)
      @tags        = tags
      @tool_names  = tool_names
      @arguments   = arguments
      @history     = history
      @config_file = config_file
    end

    # The current state of all available configured tools regardless of whether they are disabled
    #
    # @return [Hash] hash representing all of the configured tools
    def to_h = configured
    alias inspect to_h

    # Provides a collection of all configured tools instantiated as Tool instances
    #
    # @return [Array<Tool>] the full collection of all Tool instances
    def all
      configured.map { |tool_name, config| Tool.new(tool_name, config: config, history: @history) }
    end
    alias to_a all

    # Provides a collection of all tools that run in the default batch
    #
    # @return [Array<Tool>] the full collection of batch-included Tool instances
    def enabled = @enabled ||= all.reject(&:skip_in_batch?)

    # Provides a collection of all explicitly-specified-via-command-line tools as Tool instances
    #
    # @return [Array<Tool>] the full collection of explicitly-specified tools for a run
    def specified
      all.keep_if { |tool| named?(tool) }
    end

    # Provides a collection of all tagged-via-command-line tools as Tool instances
    #
    # @return [Array<Tool>] the full collection of tagged-via-command-line tools for a run
    def tagged
      enabled.select { |tool| tagged?(tool) }
    end

    # Provides the tools a requested tag leaves out because they run only when named
    #
    # @return [Array<Tool>] the tools with a requested tag that are excluded from the batch
    def tagged_only_by_name
      all.select { |tool| tool.skip_in_batch? && tags.intersect?(tool.tags) }
    end

    # Uses the full context of a run to provide the filtered subset of tools to use. It takes into
    # consideration: tagged tools, explicitly-specified tools, failed tools, configuration
    # (enabled/disabled), and any other relevant details that should influence whether a specific
    # tool should be run as part of the current batch being executed.
    #
    # @return [Array<Tool>] the full collection of should-be-used-for-this-run tools, in the configured order
    def current
      return enabled unless subset? || failed_keyword?

      all.select { |tool| named?(tool) || tagged?(tool) || retried?(tool) }
    end

    # Returns tools with a failure that hasn't passed since
    #
    # @return [Array<Tool>] tools with a recorded failure
    def failed_from_history
      all.select { |tool| failed?(tool) }
    end

    # What's ignored in the configuration. A request can be refused before the file is read, and there's nothing to
    # report then.
    #
    # @return [Array<Configuration::Problem>] what each warning is about
    def warnings = @loader ? @loader.warnings : []

    private

    # Determines if the current run should include a subset of a tools or the full suite of enabled
    # tools by determining if any tool names or tags were provided that would reduce the full set to
    # only a subset of relevant tools.
    #
    # @return [Boolean] true if any tool names or tags are provided via the command line
    def subset? = tool_names.any? || tags.any?

    def failed_keyword? = @arguments&.keywords&.failed? || false

    def configured = loader.configuration
    def loader = @loader ||= Configuration::Loader.new(file: @config_file)
    def tags = Array(@tags || matching_tags)
    def tool_names = Array(@tool_names || matching_tool_names)
    def tagged?(tool) = tool.matches_tags?(tags)
    def failed?(tool) = tool.failure_record.failed?
    def retried?(tool) = failed_keyword? && failed?(tool)
    def named?(tool) = tool_names.map(&:to_s).include?(tool.key.to_s)

    def matching_tool_names
      provided = @arguments&.keywords&.provided || []
      provided & configured.keys.map(&:to_s)
    end

    def matching_tags
      provided = @arguments&.keywords&.provided || []
      all_tags = all.flat_map(&:tags).uniq
      (provided & all_tags) + Array(@arguments&.tags&.raw)
    end
  end
end
