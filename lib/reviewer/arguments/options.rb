# frozen_string_literal: true

module Reviewer
  class Arguments
    # Defines the command-line flags `rvw` and `fmt` accept.
    #
    # Separate from Arguments because declaring what can be parsed and answering
    # questions about what was parsed are different jobs, and only the second
    # one needs instance state.
    module Options
      # The options that read the next argument as their value
      VALUE_OPTIONS = %w[-f --files -t --tags --format].freeze

      module_function

      # Declares every flag on the given Slop parser
      # @param opts [Slop::Options] the parser being configured
      #
      # @return [void]
      # :reek:TooManyStatements -- a flag declaration list, not branching logic
      def configure(opts, files_callback: nil, tags_callback: nil)
        # Narrowing what gets reviewed
        opts.array '-f', '--files', 'a list of comma-separated files or paths',
                   delimiter: ',', default: [], &files_callback
        opts.array '-t', '--tags', 'a list of comma-separated tags',
                   delimiter: ',', default: [], &tags_callback

        # Selecting how results are displayed
        opts.on '-r', '--raw', 'force raw output (no capturing)'
        opts.on '-j', '--json', 'output results as JSON'
        opts.string '--format', 'output format (streaming, summary, json)', default: 'streaming'

        # Reporting on Reviewer itself, then exiting early
        opts.on '-v', '--version', 'print the version'
        opts.on '-h', '--help', 'print the help'
        opts.on '-c', '--capabilities', 'output capabilities as JSON'
      end

      # Gives an option that's missing its value an empty one, so it can't take the next flag as its value
      # @param tokens [Array<String>] the command-line arguments
      #
      # @return [Array<String>] arguments that Slop reads the way they were meant
      def normalize(tokens)
        parsing_options = true
        tokens.each_with_index.flat_map do |token, index|
          parsing_options = false if token == '--'
          next [token] unless parsing_options

          missing_value = option_awaiting_value?(token) && known_option_token?(tokens[index + 1])
          [normalize_compact_files_option(token), *('' if missing_value)]
        end
      end

      def normalize_compact_files_option(token)
        return token unless token.start_with?('-f') && token.length > 2 && !token.start_with?('-f=')

        "-f=#{token.delete_prefix('-f')}"
      end

      def known_option_token?(token)
        return false unless token&.start_with?('-') && token != '--'

        Slop.parse([token]) { |opts| configure(opts) }
        true
      rescue Slop::UnknownOption
        false
      end

      def option_awaiting_value?(token)
        return true if VALUE_OPTIONS.include?(token)
        return false if token.start_with?('-f', '-t')

        token.match?(/\A-[^-]+[ft]\z/) && known_option_token?(token)
      end
    end
  end
end
