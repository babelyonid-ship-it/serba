# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Govern::PolicyPlatform::Pager, feature_category: :security_policy_management do
  let(:client) { instance_double(Govern::PolicyPlatform::Client) }
  let(:filter) { { trigger_keys: ['project.after_create'] } }

  def page(items, next_page_token = nil)
    Govern::PolicyPlatform::Page.new(items: items, next_page_token: next_page_token)
  end

  subject(:policies) { described_class.list_policies(client, **filter) }

  it 'reads every page with the largest page size', :aggregate_failures do
    allow(client).to receive(:list_policies).and_return(page([:a], 'page-2'), page([:b]))

    expect(policies).to eq(%i[a b])
    expect(client).to have_received(:list_policies)
      .with(**filter, page_size: Govern::PolicyPlatform::Limits::MAX_PAGE_SIZE, page_token: nil)
    expect(client).to have_received(:list_policies)
      .with(**filter, page_size: Govern::PolicyPlatform::Limits::MAX_PAGE_SIZE, page_token: 'page-2')
  end

  it 'raises EngineError when the service repeats a page token' do
    allow(client).to receive(:list_policies).and_return(page([:a], 'page-2'))

    expect { policies }.to raise_error(Govern::PolicyPlatform::EngineError, /repeated a page token/)
  end

  it 'raises TooManyPages past the page cap', :aggregate_failures do
    stub_const("#{described_class}::MAX_PAGES", 2)
    allow(client).to receive(:list_policies).and_return(page([:a], 'page-2'), page([:b], 'page-3'))

    expect { policies }.to raise_error(described_class::TooManyPages, 'more than 2 pages of policies match')
    expect(client).to have_received(:list_policies).twice
  end

  describe '.any_owned_policy?' do
    let(:owned) { instance_double(Govern::PolicyPlatform::Policy, name: 'organizations/o/policies/owned') }

    before do
      stub_const('Govern::PolicyPlatform::Limits::MAX_OWNER_NAMESPACE_IDS', 2)
    end

    it 'reads one policy per slice and stops at the first slice that has one', :aggregate_failures do
      allow(client).to receive(:list_policies).with(owner_namespace_ids: [1, 2], page_size: 1, **filter)
        .and_return(page([]))
      allow(client).to receive(:list_policies).with(owner_namespace_ids: [3, 4], page_size: 1, **filter)
        .and_return(page([owned]))

      expect(described_class.any_owned_policy?(client, owner_namespace_ids: [1, 2, 3, 4, 5], **filter)).to be(true)
      expect(client).to have_received(:list_policies).twice
    end

    it 'is false when no slice has a policy' do
      allow(client).to receive(:list_policies).and_return(page([]))

      expect(described_class.any_owned_policy?(client, owner_namespace_ids: [1, 2, 3], **filter)).to be(false)
    end

    it 'raises TooManyOwners without a lookup when the owners need more than the slice cap' do
      stub_const("#{described_class}::MAX_OWNER_SLICES", 1)

      expect { described_class.any_owned_policy?(client, owner_namespace_ids: [1, 2, 3], **filter) }
        .to raise_error(described_class::TooManyOwners, /more than 2 owners/)
    end
  end

  describe '.list_owned_policies' do
    let(:shared) { instance_double(Govern::PolicyPlatform::Policy, name: 'organizations/o/policies/shared') }
    let(:owned) { instance_double(Govern::PolicyPlatform::Policy, name: 'organizations/o/policies/owned') }

    before do
      stub_const('Govern::PolicyPlatform::Limits::MAX_OWNER_NAMESPACE_IDS', 2)
    end

    it 'lists each slice of owners once and keeps one copy of a policy every slice returns', :aggregate_failures do
      allow(client).to receive(:list_policies).and_return(page([shared, owned]), page([shared]))

      expect(described_class.list_owned_policies(client, owner_namespace_ids: [1, 2, 2, 3], **filter))
        .to eq([shared, owned])
      expect(client).to have_received(:list_policies).with(hash_including(owner_namespace_ids: [1, 2])).once
      expect(client).to have_received(:list_policies).with(hash_including(owner_namespace_ids: [3])).once
    end

    it 'lists nothing without owners, since an empty owner list means every policy' do
      expect(client).not_to receive(:list_policies)

      expect(described_class.list_owned_policies(client, owner_namespace_ids: [], **filter)).to be_empty
    end

    it 'raises TooManyOwners without a lookup when the owners need more than the slice cap', :aggregate_failures do
      stub_const("#{described_class}::MAX_OWNER_SLICES", 1)
      allow(client).to receive(:list_policies)

      expect { described_class.list_owned_policies(client, owner_namespace_ids: [1, 2, 3], **filter) }
        .to raise_error(described_class::TooManyOwners, /more than 2 owners/)
      expect(client).not_to have_received(:list_policies)
    end

    it 'counts distinct owners against the slice cap' do
      stub_const("#{described_class}::MAX_OWNER_SLICES", 1)
      allow(client).to receive(:list_policies).and_return(page([owned]))

      expect(described_class.list_owned_policies(client, owner_namespace_ids: [1, 2, 2, 1], **filter)).to eq([owned])
    end
  end
end
