# frozen_string_literal: true

require 'spec_helper'
require_relative '../../../../db/seeds/data_seeder/bulk_data'

# rubocop:disable RSpec/FeatureCategory -- This was created in the context of a working group: https://handbook.gitlab.com/handbook/company/working-groups/demo-test-data/
# The better group to own this would be Engineering Productivity, but that group
# does not currently support any feature categories.
RSpec.describe DataSeeder, feature_category: :not_owned, quarantine: 'https://gitlab.com/gitlab-org/gitlab/-/issues/549938' do
  it 'does not create records from the excluded factories', :aggregate_failures do
    # Creating them all takes time and this spec only cares about excluding some factories from the process,
    # so not calling original here
    allow(FactoryBot).to receive(:create)

    described_class::EXCLUDED_FACTORIES.map(&:to_sym).each do |factory_name|
      expect(FactoryBot).not_to receive(:create).with(factory_name)
    end

    described_class.new(true).seed
  end
end

RSpec.describe DataSeeder, '#reuse_existing_organization', feature_category: :not_owned do
  subject(:seeder) { described_class.new(true) }

  let_it_be_with_reload(:organization) { create(:organization) }

  # These specs call `reuse_existing_organization` directly rather than going through `seed`.
  # `DataSeeder` is reopened by every seed file - trials_seed.rb, mr_seed.rb, beautiful_data.rb and
  # bulk_data.rb each define their own `seed` - so whichever loads last wins. In a shared RSpec
  # process `seed` is therefore not a dependable entry point, and driving these specs through it
  # made them fail intermittently.
  def reuse_organization
    seeder.send(:reuse_existing_organization)
  end

  def recorded_factory_names
    names = []
    recorder = Object.new
    recorder.define_singleton_method(:factory) { |name, **_| names << name }
    # Never let `FactoryBot.modify` run for real: it mutates the global factory registry, which
    # cannot be reliably restored inside a shared RSpec process.
    allow(FactoryBot).to receive(:modify) { |&block| recorder.instance_eval(&block) }

    reuse_organization

    names
  end

  def recorded_after_build_callbacks
    callbacks = []
    declaration = Object.new
    declaration.define_singleton_method(:skip_create) { nil }
    declaration.define_singleton_method(:initialize_with) { |&block| block }
    declaration.define_singleton_method(:after) { |event, &block| callbacks << block if event == :build }
    recorder = Object.new
    recorder.define_singleton_method(:factory) { |_name, **_, &block| declaration.instance_eval(&block) }
    allow(FactoryBot).to receive(:modify) { |&block| recorder.instance_eval(&block) }

    reuse_organization

    callbacks
  end

  context 'when running on a self-managed instance outside dev/test' do
    before do
      allow(Gitlab).to receive(:dev_or_test_env?).and_return(false)
      allow(Organizations::Organization).to receive(:first).and_return(organization)
    end

    it 'redefines every organization factory' do
      expect(recorded_factory_names).to contain_exactly(:organization, :common_organization)
    end

    it 'discards attributes a factory assigned to the shared organization', :aggregate_failures do
      callbacks = recorded_after_build_callbacks
      organization.name = 'Organization #13'

      callbacks.each { |callback| callback.call(organization) }

      expect(callbacks.size).to eq(2)
      expect(organization).not_to be_changed
    end

    context 'when only one of the organization factories is registered' do
      before do
        allow(FactoryBot.factories).to receive(:registered?).with(:organization).and_return(false)
        allow(FactoryBot.factories).to receive(:registered?).with(:common_organization).and_return(true)
      end

      it 'redefines only the registered one' do
        expect(recorded_factory_names).to contain_exactly(:common_organization)
      end
    end

    context 'when not quiet' do
      subject(:seeder) { described_class.new }

      it 'resolves the existing organization' do
        allow(FactoryBot).to receive(:modify)

        expect { reuse_organization }
          .to output(/Reusing existing organization ##{organization.id} \(#{organization.path}\)/)
          .to_stdout
      end
    end

    context 'when the instance has no organization' do
      before do
        allow(Organizations::Organization).to receive(:first).and_return(nil)
      end

      it 'does nothing' do
        expect(FactoryBot).not_to receive(:modify)

        reuse_organization
      end
    end

    context 'when no organization factory is registered' do
      before do
        allow(FactoryBot.factories).to receive(:registered?).and_return(false)
      end

      it 'does nothing' do
        expect(FactoryBot).not_to receive(:modify)

        reuse_organization
      end
    end
  end

  # The validation being worked around is skipped in dev/test, so this must be too. This spec is the
  # guard rail that keeps the global factory registry intact under RSpec.
  context 'when running in dev or test' do
    before do
      allow(Gitlab).to receive(:dev_or_test_env?).and_return(true)
    end

    it 'does not touch the factory registry' do
      expect(FactoryBot).not_to receive(:modify)

      reuse_organization
    end
  end
end
# rubocop:enable RSpec/FeatureCategory
