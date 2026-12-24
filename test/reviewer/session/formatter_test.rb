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

        assert_equal ['Unrecognized: lsit', 'Check the name', "lsit: did you mean 'list'?", 'A hint'], text
        assert_equal({ 'code' => 'unrecognized_selector', 'message' => 'Unrecognized: lsit. Check the name',
                       'suggestions' => { 'lsit' => 'list' }, 'hint' => 'A hint' }, json['error'])
        assert_equal Report.empty_summary.transform_keys(&:to_s), json['summary']
      end

      def test_no_reviewable_files
        out, _err = capture_subprocess_io { formatter.no_reviewable_files(keywords: %w[staged]) }
        assert_match(/no.*staged.*files/i, out)
      end

      def test_no_reviewable_files_with_multiple_keywords
        out, _err = capture_subprocess_io { formatter.no_reviewable_files(keywords: %w[staged modified]) }
        assert_match(/staged/, out)
        assert_match(/modified/, out)
      end

      private

      def report(error, json:) = capture_subprocess_io { formatter.usage_error(error, json: json) }.first
    end
  end
end
