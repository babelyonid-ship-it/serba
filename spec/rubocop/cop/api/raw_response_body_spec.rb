# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/api/raw_response_body'

RSpec.describe RuboCop::Cop::API::RawResponseBody, :config, feature_category: :api do
  def message
    'Do not return raw data. Present an entity with `present ..., with: Entity` ' \
      'and declare it with `success model: Entity`, or declare a `schema:` in the `success` call. ' \
      'https://docs.gitlab.com/development/api_styleguide/#defining-endpoint-success'
  end

  describe 'present without an entity' do
    it 'registers an offense for a bare present' do
      expect_offense(<<~RUBY, msg: message)
        get do
          present data
          ^^^^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense when the options have no with' do
      expect_offense(<<~RUBY, msg: message)
        get do
          present data, current_user: current_user
          ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense for with: nil' do
      expect_offense(<<~RUBY, msg: message)
        get do
          present data, with: nil
          ^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense inside a helper method' do
      expect_offense(<<~RUBY, msg: message)
        helpers do
          def fetch!(project)
            present transform_data(project)
            ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^ %{msg}
          end
        end
      RUBY
    end

    it 'does not register an offense for a constant entity' do
      expect_no_offenses(<<~RUBY)
        get do
          present data, with: Entities::X, current_user: current_user
        end
      RUBY
    end

    it 'does not register an offense for a dynamic entity' do
      expect_no_offenses(<<~RUBY)
        get do
          present data, with: entity_class
        end
      RUBY
    end

    it 'does not register an offense when the options include a splat' do
      expect_no_offenses(<<~RUBY)
        get do
          present data, **opts
          present data, current_user: current_user, **opts
        end
      RUBY
    end

    it 'does not register an offense for a positional splat' do
      expect_no_offenses(<<~RUBY)
        get do
          present *args
        end
      RUBY
    end

    it 'does not register an offense when the second argument is not a hash literal' do
      expect_no_offenses(<<~RUBY)
        get do
          present data, options
        end
      RUBY
    end
  end

  describe 'a route that ends with raw data' do
    it 'registers an offense for a hash literal' do
      expect_offense(<<~RUBY, msg: message)
        desc 'Get info' do
          success code: 200, message: 'OK'
        end
        get do
          status 200

          {
          ^ %{msg}
            workspace_id: 1
          }
        end
      RUBY
    end

    it 'registers an offense for response.payload' do
      expect_offense(<<~RUBY, msg: message)
        desc 'Get config' do
          success code: 200, message: 'OK'
        end
        get do
          response = service.execute
          status 200
          response.payload
          ^^^^^^^^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense for an array literal' do
      expect_offense(<<~RUBY, msg: message)
        desc 'List things' do
          success code: 200, message: 'OK'
        end
        get do
          [1, 2]
          ^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense when success is an array of responses without a model' do
      expect_offense(<<~RUBY, msg: message)
        desc 'Get a thing' do
          success [{ code: 200, message: 'ok' }, { code: 404, message: 'x' }]
        end
        get do
          { id: 1 }
          ^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense when success has no code' do
      expect_offense(<<~RUBY, msg: message)
        desc 'Get a thing' do
          success message: 'ok'
        end
        get do
          { id: 1 }
          ^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense when success mixes a bodyless code with a body code' do
      expect_offense(<<~RUBY, msg: message)
        desc 'Get a thing' do
          success [{ code: 200, message: 'ok' }, { code: 204 }]
        end
        get do
          { id: 1 }
          ^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'registers an offense when an inner block uses a numbered parameter' do
      expect_offense(<<~RUBY, msg: message)
        desc 'Get a thing' do
          success code: 200, message: 'ok'
        end
        get do
          items.each { process(_1) }
          { id: 1 }
          ^^^^^^^^^ %{msg}
        end
      RUBY
    end

    it 'does not register an offense for a bodyless code' do
      expect_no_offenses(<<~RUBY)
        desc 'Delete a thing' do
          success code: 204
        end
        delete do
          no_content!
        end

        desc 'Delete another thing' do
          success code: 204
        end
        delete ':id' do
          status 204
        end
      RUBY
    end

    it 'does not register an offense for code 205' do
      expect_no_offenses(<<~RUBY)
        desc 'Reset a thing' do
          success code: 205
        end
        post do
          { id: 1 }
        end
      RUBY
    end

    it 'does not register an offense for a redirect' do
      expect_no_offenses(<<~RUBY)
        desc 'Go' do
          success code: 302
        end
        get do
          redirect 'https://example.com'
        end
      RUBY
    end

    it 'does not register an offense when the code is not a literal' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          success code: CODE, message: 'ok'
        end
        get do
          { id: 1 }
        end
      RUBY
    end

    it 'does not register an offense when a response definition is dynamic' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          success [{ code: 200 }, response_options]
        end
        get do
          { id: 1 }
        end
      RUBY
    end

    it 'does not register an offense when a schema is declared' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          success code: 200, schema: 'foo'
        end
        get do
          { id: 1 }
        end
      RUBY
    end

    it 'does not register an offense when a model is declared' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          success Entities::X
        end
        get do
          { id: 1 }
        end

        desc 'Get another thing' do
          success code: 200, model: Entities::X
        end
        get ':id' do
          { id: 1 }
        end

        desc 'Get a third thing' do
          success [{ code: 200, message: 'ok' }, { code: 201, model: Entities::X }]
        end
        post do
          { id: 1 }
        end
      RUBY
    end

    it 'does not register an offense when the last expression is not raw data' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          success code: 200, message: 'ok'
        end
        get do
          result = { id: 1 }
          status 200
        end
      RUBY
    end

    it 'does not register an offense for an empty route' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          success code: 200
        end
        get do
        end
      RUBY
    end

    it 'does not register an offense when the desc has no success' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          detail 'Details'
        end
        get do
          { id: 1 }
        end
      RUBY
    end

    it 'does not register an offense when the route has no desc' do
      expect_no_offenses(<<~RUBY)
        get do
          { id: 1 }
        end
      RUBY
    end

    it 'does not apply the desc of an earlier route to a later route' do
      expect_no_offenses(<<~RUBY)
        desc 'Get a thing' do
          success code: 200, message: 'ok'
        end
        get do
          present thing, with: Entities::X
        end

        get ':id' do
          { id: 1 }
        end
      RUBY
    end
  end
end
