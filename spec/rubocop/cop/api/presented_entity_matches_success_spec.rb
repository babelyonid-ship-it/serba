# frozen_string_literal: true

require 'rubocop_spec_helper'
require_relative '../../../../rubocop/cop/api/presented_entity_matches_success'

RSpec.describe RuboCop::Cop::API::PresentedEntityMatchesSuccess, :config, feature_category: :api do
  def message(presented, declared)
    "This route presents `#{presented}`, but its desc block declares `#{declared}` as success. " \
      'https://docs.gitlab.com/development/api_styleguide/#defining-endpoint-success'
  end

  it 'registers an offense when the route presents another entity' do
    expect_offense(<<~RUBY, msg: message('Entities::ThingDetails', 'Entities::Thing'))
      desc 'Get a thing' do
        success Entities::Thing
      end
      get ':id' do
        present thing, with: Entities::ThingDetails
                             ^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense for the hash form' do
    expect_offense(<<~RUBY, msg: message('Entities::ThingDetails', 'Entities::Thing'))
      desc 'Create a thing' do
        success code: 201, model: Entities::Thing
      end
      post do
        thing = create_thing
        present thing, with: Entities::ThingDetails, current_user: current_user
                             ^^^^^^^^^^^^^^^^^^^^^^ %{msg}
      end
    RUBY
  end

  it 'registers an offense for each entity the route presents that is not declared' do
    expect_offense(<<~RUBY, msg: message('Entities::Bridge', 'Entities::Job'))
      desc 'Get a job' do
        success Entities::Job
      end
      get ':id' do
        if job.bridge?
          present job, with: Entities::Bridge
                             ^^^^^^^^^^^^^^^^ %{msg}
        else
          present job, with: Entities::Job
        end
      end
    RUBY
  end

  it 'does not register an offense when the route presents the declared entity' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        success Entities::Thing
        is_array true
      end
      get do
        present paginate(things), with: Entities::Thing
      end
    RUBY
  end

  it 'does not register an offense when the entity is one of several declared responses' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a job' do
        success [{ code: 200, model: Entities::Job }, { code: 200, model: Entities::Bridge }]
      end
      get ':id' do
        present job, with: Entities::Job
        present job, with: Entities::Bridge
      end
    RUBY
  end

  it 'treats names with and without the API namespace as the same entity' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        success ::API::Entities::Thing
      end
      get ':id' do
        present thing, with: Entities::Thing
        present thing, with: EE::API::Entities::Thing
      end
    RUBY
  end

  it 'does not register an offense when the desc block declares no entity' do
    expect_no_offenses(<<~RUBY)
      desc 'Delete a thing' do
        success code: 204, message: 'Thing was deleted'
      end
      delete ':id' do
        present thing, with: Entities::Thing
      end
    RUBY
  end

  it 'does not register an offense when with is not a constant' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        success Entities::Thing
      end
      get ':id' do
        present thing, with: entity_class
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

      get ':id/details' do
        present thing, with: Entities::ThingDetails
      end
    RUBY
  end

  it 'does not register an offense when the desc block declares no success' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        detail 'Gets a thing'
      end
      get ':id' do
        present thing, with: Entities::Thing
      end
    RUBY
  end

  it 'does not register an offense when the declared success is not a constant' do
    expect_no_offenses(<<~RUBY)
      desc 'Get a thing' do
        success thing_entity
      end
      get ':id' do
        present thing, with: Entities::Thing
      end
    RUBY
  end
end
