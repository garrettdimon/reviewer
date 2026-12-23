# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class Session
    class FormatterTest < Minitest::Test
      def formatter
        @formatter ||= Session::Formatter.new(Output.new)
      end

      def test_text_and_json_describe_the_same_usage_error
        error = UsageError.new(code: 'unrecognized_selector', problem: 'Unrecognized: lsit', fix: 'Check the name',
                               suggestions: { 'lsit' => 'list' }, hint: 'A hint')

        text = report(error, json: false).lines(chomp: true).reject(&:empty?)
        json = JSON.parse(report(error, json: true))

        assert_equal ['Check the name', "lsit: did you mean 'list'?", 'A hint', '✗ No tools ran. Unrecognized: lsit'], text
        assert_equal({ 'code' => 'unrecognized_selector', 'message' => 'Unrecognized: lsit. Check the name',
                       'suggestions' => { 'lsit' => 'list' }, 'hint' => 'A hint' }, json['error'])
        assert_equal Report.empty_summary.transform_keys(&:to_s), json['summary']
      end

      def test_a_name_in_another_encoding_still_ends_the_output
        error = UsageError.new(problem: 'Unrecognized: café'.encode(Encoding::ISO_8859_1))

        assert_equal "✗ No tools ran. Unrecognized: café\n", report(error, json: false).lines.last
      end

      private

      def report(error, json:) = capture_subprocess_io { formatter.usage_error(error, json: json) }.first
    end
  end
end
