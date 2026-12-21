# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/api/implicit_response_body'

RSpec.describe RuboCop::Cop::API::ImplicitResponseBody, :config, feature_category: :api do
  let(:msg) do
    'The last expression of a route becomes the response body. ' \
      'End with `present` or a status helper such as `accepted!` or `no_content!`. ' \
      'https://docs.gitlab.com/development/api_styleguide/#using-http-status-helpers'
  end

  it 'registers an offense for a route that ends with status' do
    expect_offense(<<~RUBY, msg: msg)
      post ':id/rebuild' do
        RebuildWorker.perform_async(params[:id])
        status :accepted
        ^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense for a route that has only a status call' do
    expect_offense(<<~RUBY, msg: msg)
      get 'ping' do
        status 200
        ^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense for a status computed at run time' do
    expect_offense(<<~RUBY, msg: msg)
      post 'events' do
        result = Service.new.execute
        status result.http_status
        ^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'does not register an offense for a route that ends with a literal' do
    expect_no_offenses(<<~RUBY)
      post ':id/block' do
        thing.block
        true
      end
      delete ':id' do
        thing.destroy
        1
      end
    RUBY
  end

  it 'does not register an offense for a 204 status' do
    expect_no_offenses(<<~RUBY)
      delete ':id' do
        thing.destroy
        status :no_content
      end

      delete ':id/all' do
        things.destroy_all
        status 204
      end
    RUBY
  end

  it 'does not register an offense when the body was set before the status' do
    expect_no_offenses(<<~RUBY)
      delete ':id' do
        thing.destroy
        body false
        status :ok
      end

      post do
        present thing, with: Entities::Thing
        status :created
      end
    RUBY
  end

  it 'does not register an offense when the route ends with body false' do
    expect_no_offenses(<<~RUBY)
      delete ':id' do
        thing.destroy
        body false
      end
    RUBY
  end

  it 'does not register an offense when the route presents a value' do
    expect_no_offenses(<<~RUBY)
      post ':id/rebuild' do
        status :accepted
        present thing, with: Entities::Thing
      end
    RUBY
  end

  it 'registers an offense when body is only read or set to nil before the status' do
    expect_offense(<<~RUBY, msg: msg)
      post ':id/rebuild' do
        body nil
        status :accepted
        ^^^^^^^^^^^^^^^^ %{msg}
      end
      post ':id/retry' do
        body
        status :accepted
        ^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'does not register an offense when an earlier statement sets the body' do
    expect_no_offenses(<<~RUBY)
      post do
        if params[:full]
          present thing, with: Entities::ThingDetails
        else
          present thing, with: Entities::Thing
        end
        status :created
      end
      post 'copy' do
        result = present thing, with: Entities::Thing
        status :created
      end
      post 'cached' do
        present_cached thing, with: Entities::Thing
        status :created
      end
    RUBY
  end

  it 'does not register an offense after a Grape command that sets the body' do
    expect_no_offenses(<<~RUBY)
      get 'stream' do
        stream file_enum
        status :ok
      end
      get 'sendfile' do
        sendfile path
        status 200
      end
      get 'redirect' do
        redirect url
        status :moved_permanently
      end
      delete 'no_content' do
        return_no_content
        status :ok
      end
    RUBY
  end

  it 'does not register an offense after a helper that sets the body' do
    expect_no_offenses(<<~RUBY)
      get 'blob' do
        send_git_blob(repository, blob)
        status :ok
      end

      delete ':id' do
        destroy_conditionally!(thing)
        status :accepted
      end
    RUBY
  end

  it 'registers an offense for a bare status call' do
    expect_offense(<<~RUBY, msg: msg)
      post 'jobs' do
        Worker.perform_async
        status
        ^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense for a route declared with route' do
    expect_offense(<<~RUBY, msg: msg)
      route :any, '*path' do
        status :accepted
        ^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'does not register an offense for a 304 status' do
    expect_no_offenses(<<~RUBY)
      get ':id' do
        status :not_modified
      end
      get ':id/raw' do
        status 304
      end
    RUBY
  end

  it 'registers an offense for a status call at the end of a pattern match branch' do
    expect_offense(<<~RUBY, msg: msg)
      post ':id/rebuild' do
        case result
        in { status: :success } then status :accepted
                                     ^^^^^^^^^^^^^^^^ %{msg}
        else bad_request!
        end
      end
    RUBY
  end

  it 'registers an offense for a status at the end of an unless or ternary branch' do
    expect_offense(<<~RUBY, msg: msg)
      patch ':id' do
        unless thing.update(params)
          bad_request!
        else
          status :accepted
          ^^^^^^^^^^^^^^^^ %{msg}
        end
      end
      put ':id/lock' do
        locked? ? status(:conflict) : true
                  ^^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'does not register an offense for a get call with a receiver' do
    expect_no_offenses(<<~RUBY)
      Gitlab::HTTP.get(url) do
        status :accepted
      end
    RUBY
  end

  it 'does not register an offense for a status call outside a route' do
    expect_no_offenses(<<~RUBY)
      helpers do
        def accept
          status :accepted
        end
      end
    RUBY
  end

  it 'registers an offense for a status call at the end of an if or case branch' do
    expect_offense(<<~RUBY, msg: msg)
      post ':id/rebuild' do
        if params[:async]
          RebuildWorker.perform_async(params[:id])
          status :accepted
          ^^^^^^^^^^^^^^^^ %{msg}
        else
          present thing, with: Entities::Thing
        end
      end
      get ':id/evidence' do
        case thing.state
        when :ready then status :ok
                         ^^^^^^^^^^ %{msg}
        else status :not_found
             ^^^^^^^^^^^^^^^^^ %{msg}
        end
      end
    RUBY
  end

  it 'registers an offense for a status call before rescue' do
    expect_offense(<<~RUBY, msg: msg)
      delete '/lock' do
        unlock!
        status :ok
        ^^^^^^^^^^ %{msg}
      rescue LockError
        conflict!
      end
    RUBY
  end

  it 'registers an offense in a rescue clause even when the main body sets the body' do
    expect_offense(<<~RUBY, msg: msg)
      post do
        thing = Service.execute!
        present thing
      rescue ServiceError
        status :conflict
        ^^^^^^^^^^^^^^^^ %{msg}
      end

      delete ':id' do
        destroy_conditionally!(thing)
      rescue ServiceError
        status :conflict
        ^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense after a stream or sendfile call without a value' do
    expect_offense(<<~RUBY, msg: msg)
      post 'stream' do
        stream
        status :accepted
        ^^^^^^^^^^^^^^^^ %{msg}
      end
      post 'sendfile' do
        sendfile
        status :accepted
        ^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense for a status call at the end of a rescue clause' do
    expect_offense(<<~RUBY, msg: msg)
      delete '/lock' do
        unlock!
        no_content!
      rescue LockError
        status :conflict
        ^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense for a status call at the end of the else branch of a rescue' do
    expect_offense(<<~RUBY, msg: msg)
      post ':id/rebuild' do
        begin
          rebuild!
        rescue RebuildError
          bad_request!
        else
          status :ok
          ^^^^^^^^^^ %{msg}
        end
      end
    RUBY
  end

  it 'does not register an offense when the main body of a rescue sets the body before else' do
    expect_no_offenses(<<~RUBY)
      post ':id/rebuild' do
        begin
          present thing, with: Entities::Thing
        rescue RebuildError
          bad_request!
        else
          status :ok
        end
      end
    RUBY
  end

  it 'does not register an offense when a longer main body of a rescue sets the body before else' do
    expect_no_offenses(<<~RUBY)
      post ':id/rebuild' do
        begin
          thing = rebuild!
          present thing, with: Entities::Thing
        rescue RebuildError
          bad_request!
        else
          status :ok
        end
      end
    RUBY
  end

  it 'registers an offense for a status call in the else branch of a rescue with an empty main body' do
    expect_offense(<<~RUBY, msg: msg)
      post ':id/rebuild' do
        begin
        rescue RebuildError
          bad_request!
        else
          status :ok
          ^^^^^^^^^^ %{msg}
        end
      end
    RUBY
  end

  it 'does not register an offense when the body is set earlier in an explicit begin block' do
    expect_no_offenses(<<~RUBY)
      post ':id/rebuild' do
        begin
          present thing, with: Entities::Thing
          status :ok
        end
      end
    RUBY
  end

  it 'registers an offense for a status call before ensure' do
    expect_offense(<<~RUBY, msg: msg)
      delete '/lock' do
        unlock!
        status :ok
        ^^^^^^^^^^ %{msg}
      ensure
        release!
      end
    RUBY
  end

  it 'does not register an offense when the body is set before the branch' do
    expect_no_offenses(<<~RUBY)
      delete '/lock' do
        body false
        if unlocked?
          status :ok
        end
      rescue LockError
        conflict!
      end
    RUBY
  end

  it 'does not register an offense for an empty route' do
    expect_no_offenses(<<~RUBY)
      get 'ping' do
      end
    RUBY
  end
end
