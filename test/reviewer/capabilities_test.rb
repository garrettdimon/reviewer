# frozen_string_literal: true

require 'test_helper'

module Reviewer
  class CapabilitiesTest < Minitest::Test
    def setup
      @capabilities = Capabilities.new(tools: Reviewer.tools)
    end

    def test_to_h_returns_hash
      result = @capabilities.to_h
      assert_kind_of Hash, result
    end

    def test_includes_version
      result = @capabilities.to_h
      assert_equal Reviewer::VERSION, result[:version]
    end

    def test_includes_tools_array
      result = @capabilities.to_h
      assert_kind_of Array, result[:tools]
    end

    def test_tools_have_required_keys
      result = @capabilities.to_h
      tool = result[:tools].first
      assert tool.key?(:key), 'Tool should have :key'
      assert tool.key?(:name), 'Tool should have :name'
      assert tool.key?(:description), 'Tool should have :description'
      assert tool.key?(:tags), 'Tool should have :tags'
      assert tool.key?(:skip_in_batch), 'Tool should have :skip_in_batch'
      assert tool.key?(:commands), 'Tool should have :commands'
    end

    def test_tool_commands_include_review_and_format
      result = @capabilities.to_h
      tool = result[:tools].first
      assert tool[:commands].key?(:review), 'Commands should have :review'
      assert tool[:commands].key?(:format), 'Commands should have :format'
    end

    def test_says_which_tools_are_required
      config = { required: true, commands: { review: 'ls' } }
      tools = { audit: config, lint: config.except(:required) }.map { |key, settings| Tool.new(key, config: settings, history: nil) }
      collection = Struct.new(:all, :warnings).new(tools, [])

      required = Capabilities.new(tools: collection).to_h[:tools].map { |tool| tool[:required] }

      assert_equal [true, false], required
    end

    def test_says_which_tools_accept_files
      accepts_files = @capabilities.to_h[:tools].to_h { |tool| tool.values_at(:key, :accepts_files) }

      assert_equal [true, false], accepts_files.values_at('file_pattern_tool', 'list')
    end

    def test_tool_key_is_string
      result = @capabilities.to_h
      tool = result[:tools].first
      assert_kind_of String, tool[:key]
    end

    def test_includes_keywords
      result = @capabilities.to_h
      assert_kind_of Hash, result[:keywords]
      %i[staged unstaged modified untracked branched].each do |keyword|
        assert result[:keywords].key?(keyword), "missing #{keyword}"
      end
    end

    def test_includes_scenarios
      result = @capabilities.to_h
      assert_kind_of Hash, result[:scenarios]
      assert result[:scenarios].key?(:before_commit)
      assert result[:scenarios].key?(:during_development)
      assert result[:scenarios].key?(:full_review)
      assert_equal 'rvw branched', result[:scenarios][:before_pull_request]
    end

    def test_to_json_returns_string
      result = @capabilities.to_json
      assert_kind_of String, result
    end

    def test_to_json_is_valid_json
      result = @capabilities.to_json
      parsed = JSON.parse(result)
      assert_kind_of Hash, parsed
    end

    def test_to_json_matches_to_h
      json = @capabilities.to_json
      parsed = JSON.parse(json, symbolize_names: true)
      assert_equal @capabilities.to_h, parsed
    end

    # Agents are told to pass only names present in this payload, so anything
    # missing from it is a name they can never use.
    def test_keywords_match_the_reserved_list_rather_than_a_second_copy
      result = @capabilities.to_h

      assert_equal Arguments::Keywords::RESERVED.sort, result[:keywords].keys.map(&:to_s).sort
    end

    def test_exposes_a_top_level_tag_list
      result = @capabilities.to_h

      assert result.key?(:tags), 'Expected a top-level tags list for -t selection'
      assert_includes result[:tags], 'html', 'Expected tags from skip_in_batch tools'
    end
  end
end
