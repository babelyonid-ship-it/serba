# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../../rubocop/cop/gitlab/authz/avoid_granular_token_todo'

RSpec.describe RuboCop::Cop::Gitlab::Authz::AvoidGranularTokenTodo, feature_category: :permissions do
  it 'flags a todo marker with a work item link' do
    expect_offense(<<~RUBY)
      route_setting :authorization, todo: 'https://gitlab.com/gitlab-org/gitlab/-/work_items/1'
                                    ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ Decide how granular tokens authorize this endpoint: declare `permissions:` with a boundary, or a `skip_granular_token_authorization:` reason. If the decision has to wait, use `todo: true` and disable this cop with a link to an open work item that tracks it. See https://docs.gitlab.com/development/permissions/granular_access/rest_api_implementation_guide/#deferring-granular-token-authorization
    RUBY
  end

  it 'flags a todo marker set to true' do
    expect_offense(<<~RUBY)
      route_setting :authorization, todo: true
                                    ^^^^^^^^^^ Decide how granular tokens authorize this endpoint: [...]
    RUBY
  end

  it 'flags a todo marker next to other authorization options' do
    expect_offense(<<~RUBY)
      route_setting :authorization,
        assignable_when: [:admin],
        todo: true
        ^^^^^^^^^^ Decide how granular tokens authorize this endpoint: [...]
    RUBY
  end

  it 'does not flag an endpoint with a permission' do
    expect_no_offenses(<<~RUBY)
      route_setting :authorization, permissions: :read_widget, boundary_type: :project
    RUBY
  end

  it 'does not flag a skip reason' do
    expect_no_offenses(<<~RUBY)
      route_setting :authorization, skip_granular_token_authorization: :public_endpoint
    RUBY
  end

  it 'does not flag a todo key in another route setting' do
    expect_no_offenses(<<~RUBY)
      route_setting :lifecycle, todo: true
    RUBY
  end

  it 'does not flag a todo key in another method call' do
    expect_no_offenses(<<~RUBY)
      present todo, with: Entities::Todo, todo: true
    RUBY
  end
end
