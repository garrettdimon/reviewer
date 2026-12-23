# frozen_string_literal: true

require 'slop'

require_relative 'arguments/options'
require_relative 'arguments/keywords'
require_relative 'arguments/files'
require_relative 'arguments/tags'

module Reviewer
  # Handles option parsing for `rvw` and `fmt` commands
  #
  # @example
  #
  #   `rvw`
  #   `rvw -t ruby`
  #   `rvw -f ./example.rb,./example_test.rb`
  #   `rvw staged`
  #   `rvw --files ./example.rb,./example_test.rb --tags syntax`
  #   `rvw ruby staged`
  #
  class Arguments
    # Valid output format options for the --format flag
    KNOWN_FORMATS = %i[streaming summary json].freeze

    # @!attribute options
    #   @return [Slop::Result] the parsed command-line options
    attr_reader :options

    attr_reader :output

    # Whether the caller expects JSON, even when the options as a whole can't be parsed
    # @param options [Array<String>] the command-line arguments
    #
    # @return [Boolean] true for --json, --format json or --capabilities
    def self.json_requested?(options)
      parsed = Slop.parse(Options.normalize(options), suppress_errors: true) { |parser| Options.configure(parser) }

      parsed[:json] || parsed[:capabilities] || parsed[:format] == 'json'
    end

    # Ruby labels arguments with the locale's encoding. Under `LC_ALL=C` a name like `café.rb` gets
    # no usable encoding and can't be written as JSON, so it's read as UTF-8 instead. A name that's
    # valid in the locale, or isn't UTF-8 either, stays as it was given.
    # @param text [String] a command-line argument
    #
    # @return [String] the same bytes, labelled with an encoding they're valid in when there is one
    def self.readable(text)
      return text if text.valid_encoding? && text.encoding != Encoding::BINARY

      utf8 = String.new(text, encoding: Encoding::UTF_8)
      utf8.valid_encoding? ? utf8 : text
    end

    # Parses command-line arguments and makes them available as tags, files, and keywords.
    # @param options [Array<String>] the command-line arguments to parse (defaults to ARGV)
    # @param output [Output] the console output handler for displaying messages
    #
    # @example Using all options: `rvw keyword_one keyword_two --files ./example.rb,./example_test.rb --tags syntax`
    #   reviewer = Reviewer::Arguments.new
    #   reviewer.files.to_a # => ['./example.rb','./example_test.rb']
    #   reviewer.tags.to_a # => ['syntax']
    #   reviewer.keywords.to_a # => ['keyword_one', 'keyword_two']
    #
    # @return [self]
    def initialize(options = ARGV, output: Output.new)
      @output = output
      @raw_options = options.to_a.map { |option| self.class.readable(option) }
      @missing_values = []
      @parser = Slop::Options.new
      Options.configure(@parser, files_callback: validation_callback(:files), tags_callback: validation_callback(:tags))
      @options = @parser.parse(Options.normalize(@raw_options))
    end

    private

    def session_formatter = @session_formatter ||= Session::Formatter.new(output)

    public

    # Converts the arguments to a hash for versatility
    #
    # @return [Hash] The files, tags, and keywords collected from the command line options
    def to_h
      {
        files: files.raw,
        tags: tags.raw,
        keywords: keywords.raw
      }
    end
    alias inspect to_h

    # The tag arguments collected from the command line via the `-t` or `--tags` flag
    #
    # @return [Arguments::Tags] a collection of the tag arguments collected from the command-line
    def tags = @tags ||= Arguments::Tags.new(provided: options[:tags])

    # The file arguments collected from the command line via the `-f` or `--files` flag
    #
    # @return [Arguments::Files] a collection of the file arguments collected from the command-line
    def files
      @files ||= Arguments::Files.new(
        provided: options[:files],
        keywords: keywords.for_files,
        output: output
      )
    end

    # The leftover arguments collected from the command line without being associated with a flag
    #
    # @return [Arguments::Keywords] a collection of the leftover arguments as keywords
    def keywords = @keywords ||= Arguments::Keywords.new(options.arguments)

    # What the caller asked for, with Git keywords already resolved to files
    #
    # @return [Hash] the requested tools, tags and keywords, and the requested files
    def request = { selectors: (keywords.provided + tags.raw.map(&:to_s)).uniq, files: files.to_a }

    # Whether the --help flag was passed
    #
    # @return [Boolean] true if help was requested
    def help? = options[:help]

    # Whether the --version flag was passed
    #
    # @return [Boolean] true if version was requested
    def version? = options[:version]

    # Whether to force raw/passthrough output regardless of tool count
    #
    # @return [Boolean] true if raw output mode is requested
    def raw? = options[:raw]

    # Whether to output results as JSON
    #
    # @return [Boolean] true if JSON output mode is requested
    def json? = options[:json]

    # Whether the --capabilities flag was passed
    #
    # @return [Boolean] true if capabilities were requested
    def capabilities? = options[:capabilities]

    # Whether a files option was supplied without a usable value
    #
    # @return [Boolean] true when any -f/--files occurrence is empty
    def invalid_files_option? = @missing_values.include?(:files)

    # Whether a tags option was supplied without a tag, which could otherwise select every tool
    #
    # @return [Boolean] true when any -t/--tags occurrence is empty
    def invalid_tags_option? = @missing_values.include?(:tags)

    # Whether any option that needs a value was supplied without one
    #
    # @return [Boolean] true when a files or tags option is empty
    def missing_value? = @missing_values.any?

    # The output format for results
    #
    # @return [Symbol] the output format (:streaming, :summary, or :json)
    def format = @format ||= requested_format

    # Whether output should be streamed directly (not captured for later formatting)
    #
    # @return [Boolean] true if in streaming mode
    def streaming? = format == :streaming

    # Determines the appropriate runner strategy based on CLI flags
    #
    # @param multiple_tools [Boolean] whether multiple tools are being run
    # @return [Class] the strategy class (Captured or Passthrough)
    def runner_strategy(multiple_tools:)
      return Runner::Strategies::Captured if format == :json
      return Runner::Strategies::Passthrough if raw?
      return Runner::Strategies::Captured unless streaming?

      multiple_tools ? Runner::Strategies::Captured : Runner::Strategies::Passthrough
    end

    private

    # An unknown format is warned about here, so `format` remembers the answer to say it only once
    def requested_format
      return :json if json?

      value = options[:format].to_sym
      return value if KNOWN_FORMATS.include?(value)

      session_formatter.invalid_format(options[:format], KNOWN_FORMATS) unless missing_value?
      :streaming
    end

    # Slop passes every value so far, so each occurrence is checked by what it added
    def validation_callback(option)
      previous_count = 0
      lambda do |values|
        added = Array(values).drop(previous_count)
        @missing_values << option if added.all? { |value| value.strip.empty? }
        previous_count += added.size
      end
    end
  end
end
