# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Claim for Identity', feature_category: :cell do
  let_it_be(:user) { create(:user) }

  subject! { build(:identity, user: user, provider: 'github', extern_uid: '12345') }

  it_behaves_like 'creating new claims'
  it_behaves_like 'deleting existing claims'

  it_behaves_like 'updating existing claims' do
    let(:transform_attributes) { { extern_uid: '67890' } }
  end

  context 'when the provider changes' do
    it_behaves_like 'updating existing claims' do
      let(:transform_attributes) { { provider: 'bitbucket' } }
    end
  end

  context 'when the Topology Service would refuse the claim' do
    subject! { build(:identity, user: user, provider: 'github', extern_uid: "123\n45") }

    it_behaves_like 'not creating claims'
    it_behaves_like 'not deleting claims'

    context 'when the record changes to another value the Topology Service would refuse' do
      include_context 'with claiming tools'

      subject! { super().tap(&:save!) }

      it 'saves the record without invoking claiming logic' do
        expect_no_begin_update(:save)
        expect_no_commit_update
        expect_no_rollback_update

        expect(subject.update!(extern_uid: "678\n90")).to be(true) # rubocop:disable RSpec/NamedSubject -- subject is defined at the top level for the shared examples
        expect(Cells::OutstandingLease.count).to eq(0)
      end
    end
  end

  context 'when claims feature is disabled' do
    before do
      stub_feature_flags(cells_claims_identities: false)
    end

    it_behaves_like 'not creating claims'
    it_behaves_like 'not deleting claims'

    context 'when updating the record' do
      include_context 'with claiming tools'

      subject! { super().tap(&:save!) }

      it 'saves the record without invoking claiming logic' do
        expect_no_begin_update(:save)
        expect_no_commit_update
        expect_no_rollback_update

        expect(subject.update!(extern_uid: '67890')).to be(true) # rubocop:disable RSpec/NamedSubject -- subject is defined at the top level for the shared examples
        expect(Cells::OutstandingLease.count).to eq(0)
      end
    end
  end

  describe 'claims verification' do
    include_context 'with claiming tools'

    let(:service) { Cells::Claims::VerificationService.new(Identity, timeout: 1.minute) }
    let(:no_records) { Gitlab::Cells::TopologyService::Claims::V1::ListRecordsResponse.new(records: []) }
    let(:begin_update_response) do
      Gitlab::Cells::TopologyService::Claims::V1::BeginUpdateResponse.new(
        lease_uuid: Gitlab::Cells::TopologyService::Types::V1::UUID.new(value: lease_uuid))
    end

    before do
      stub_const('Cells::Claims::VerificationService::RECENTLY_CHANGED_THRESHOLD', 0.seconds)
      allow(claim_service).to receive_messages(cell_id: 1, list_records: no_records)
    end

    context 'when an identity has no claim in the Topology Service' do
      let_it_be(:identity) { create(:identity, user: user, provider: 'github', extern_uid: '12345') }

      it 'creates the claim' do
        expect(claim_service).to receive(:begin_update) do |args|
          expect(args[:create_records].pluck(:claim))
            .to eq([{ identity: { provider: 'github', extern_uid: '12345' } }])

          begin_update_response
        end
        expect(claim_service).to receive(:commit_update)

        service.execute
      end
    end

    context 'when an identity is group SAML' do
      let_it_be(:identity) do
        create(:identity, :skip_validate, user: user, provider: 'group_saml', extern_uid: '12345')
      end

      it 'creates no claim and reports no drift' do
        expect(claim_service).not_to receive(:begin_update)
        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        service.execute
      end
    end

    context 'when the Topology Service would refuse the claim of an identity' do
      let_it_be(:identity) { create(:identity, user: user, provider: 'github', extern_uid: "123\n45") }

      it 'creates no claim and reports no drift' do
        expect(claim_service).not_to receive(:begin_update)
        expect(Gitlab::ErrorTracking).not_to receive(:track_exception)

        service.execute
      end
    end
  end
end
