# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/api/no_content_success_response'

RSpec.describe RuboCop::Cop::API::NoContentSuccessResponse, :config, feature_category: :api do
  let(:msg) do
    'This route can answer `204 No Content` without a body. ' \
      "Declare `success code: 204, message: '...'`, in a success list if other branches answer otherwise. " \
      'https://docs.gitlab.com/development/api_styleguide/#defining-endpoint-success'
  end

  it 'registers an offense for an entity on a route that ends with destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'registers an offense when destroy_conditionally! takes a block' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success code: 200, model: Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        destroy_conditionally!(thing) do |thing|
          DestroyService.new(thing).execute
        end
      end
    RUBY
  end

  it 'registers an offense when destroy_conditionally! takes a numbered-parameter block' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        destroy_conditionally!(thing) { _1.destroy }
      end
    RUBY
  end

  context 'with Ruby 3.4 syntax' do
    include_context 'ruby 3.4'

    it 'registers an offense when destroy_conditionally! takes an it block' do
      expect_offense(<<~RUBY, msg: msg)
        desc 'Delete a thing' do
          success Entities::Thing
          ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
        end
        delete ':id' do
          destroy_conditionally!(thing) { it.destroy }
        end
      RUBY
    end

    it 'registers an offense for a route written as an it block' do
      expect_offense(<<~RUBY, msg: msg)
        desc 'Delete a thing' do
          success Entities::Thing
          ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
        end
        delete ':id' do
          it
          no_content!
        end
      RUBY
    end
  end

  it 'does not register an offense when the destroy_conditionally! block sets another status' do
    expect_no_offenses(<<~RUBY)
      desc 'Delete a thing' do
        success Entities::Thing
      end
      delete ':id' do
        destroy_conditionally!(thing) do |thing|
          thing.destroy
          status 200
        end
      end
    RUBY
  end

  it 'registers an offense when one branch of a trailing if ends with destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Disable a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      patch ':id/disable' do
        if result[:status] == :success
          destroy_conditionally!(thing)
        else
          bad_request!(result[:message])
        end
      end
    RUBY
  end

  it 'registers an offense for a ternary that can end with destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Revoke a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        result.success? ? destroy_conditionally!(thing) : bad_request!(result.message)
      end
    RUBY
  end

  it 'registers an offense when a case branch ends with destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        case result
        when :ok then destroy_conditionally!(thing)
        else bad_request!
        end
      end
    RUBY
  end

  it 'registers an offense when a pattern match branch ends with destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        case result
        in { status: :success } then destroy_conditionally!(thing)
        end
      end
    RUBY
  end

  it 'registers an offense when the route ends with destroy_conditionally! before a rescue' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        authorize_destroy!
        destroy_conditionally!(thing)
      rescue ActiveRecord::RecordNotDestroyed
        bad_request!
      end
    RUBY
  end

  it 'registers an offense when the else of a rescue ends with destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        begin
          authorize_destroy!
        rescue Gitlab::Access::AccessDeniedError
          forbidden!
        else
          destroy_conditionally!(thing)
        ensure
          log_deletion
        end
      end
    RUBY
  end

  it 'registers an offense when a rescue clause ends with destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Archive a thing' do
        success code: 200
        ^^^^^^^^^^^^^^^^^ %{msg}
      end
      post ':id/archive' do
        archive!(thing)
      rescue ArchiveError
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'registers an offense when destroy_conditionally! runs before the else of a rescue' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        begin
          destroy_conditionally!(thing)
        rescue ActiveRecord::RecordNotDestroyed
          bad_request!
        else
          present thing, with: Entities::Thing
        end
      end
    RUBY
  end

  it 'does not register an offense when every branch presents an entity' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        success Entities::Thing
      end
      get ':id' do
        if params[:full]
          present thing, with: Entities::Thing
        else
          present thing.summary, with: Entities::Thing
        end
      rescue ActiveRecord::RecordNotFound
        not_found!
      end
    RUBY
  end

  it 'registers an offense for another code on a route that ends with no_content!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success code: 200, message: 'Thing was deleted'
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      params do
        requires :id, type: Integer
      end
      delete ':id' do
        thing.destroy
        no_content!
      end
    RUBY
  end

  it 'registers an offense for a 204 response with a model' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success code: 204, model: Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        no_content!
      end
    RUBY
  end

  it 'registers an offense for a 204 response with a schema' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success code: 204, schema: 'Thing'
        ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        no_content!
      end
    RUBY
  end

  it 'does not register an offense for a 204 response without a body' do
    expect_no_offenses(<<~RUBY)
      desc 'Delete a thing' do
        success code: 204, message: 'Thing was deleted'
      end
      delete ':id' do
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'does not register an offense when one of several responses is a 204' do
    expect_no_offenses(<<~RUBY)
      desc 'Delete a thing' do
        success [{ code: 200, model: Entities::Thing }, { code: 204, message: 'Thing was deleted' }]
      end
      delete ':id' do
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'registers an offense when no_content! halts the route before its end' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Get a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      get ':id' do
        no_content! unless thing
        present thing, with: Entities::Thing
      end
    RUBY
  end

  it 'does not register an offense when no_content! halts the route and a 204 is declared' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        success [{ code: 200, model: Entities::Thing }, { code: 204, message: 'No thing' }]
      end
      get ':id' do
        no_content! unless thing
        present thing, with: Entities::Thing
      end
    RUBY
  end

  it 'registers an offense when accepted! follows destroy_conditionally!' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success code: 202
        ^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        destroy_conditionally!(thing) { |thing| thing.async_destroy }
        accepted!
      end
    RUBY
  end

  it 'registers an offense when destroy_conditionally! runs before a present' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success Entities::Thing
        ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        destroy_conditionally!(thing) if params[:force]
        present thing, with: Entities::Thing
      end
    RUBY
  end

  it 'does not register an offense without a desc block' do
    expect_no_offenses(<<~RUBY)
      delete ':id' do
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'does not use the desc block of an earlier route' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        success Entities::Thing
      end
      get ':id' do
        present thing, with: Entities::Thing
      end

      delete ':id' do
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'registers an offense for a success hash without a code' do
    expect_offense(<<~RUBY, msg: msg)
      desc 'Delete a thing' do
        success message: 'Deleted'
        ^^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
      delete ':id' do
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'does not register an offense when the desc block declares no success' do
    expect_no_offenses(<<~RUBY)
      desc 'Delete a thing' do
        detail 'Deletes a thing'
      end
      delete ':id' do
        destroy_conditionally!(thing)
      end
    RUBY
  end

  it 'does not register an offense for an empty route' do
    expect_no_offenses(<<~RUBY)
      desc 'Delete a thing' do
        success Entities::Thing
      end
      delete ':id' do
      end
    RUBY
  end
end
