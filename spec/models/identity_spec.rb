# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Identity do
  it_behaves_like 'cells claimable model',
    subject_type: Cells::Claimable::CLAIMS_SUBJECT_TYPE::USER,
    subject_key: :user_id,
    source_type: Cells::Claimable::CLAIMS_SOURCE_TYPE::RAILS_TABLE_IDENTITIES,
    claiming_attributes: [:extern_uid],
    organization_key: Proc

  describe '#cells_claims_metadata', feature_category: :cell do
    let_it_be(:user) { create(:user) }

    let(:identity) { build_stubbed(:identity, user: user, provider: 'github', extern_uid: '12345') }
    let(:claim_metadata) { identity.cells_claims_metadata.first }

    before do
      stub_config_cell(enabled: true)
    end

    it 'claims the provider and the extern_uid together' do
      expect(claim_metadata[:claim]).to eq(identity: { provider: 'github', extern_uid: '12345' })
    end

    it 'names the user as the subject' do
      expect(claim_metadata[:subject]).to eq(type: Cells::Claimable::CLAIMS_SUBJECT_TYPE::USER, id: user.id)
    end

    it 'carries the organization of the user' do
      expect(claim_metadata[:organization_id]).to eq(user.organization_id)
    end

    context 'when the cells_claims_organization_id_in_begin_update feature flag is disabled' do
      before do
        stub_feature_flags(cells_claims_organization_id_in_begin_update: false)
      end

      it 'carries no organization' do
        expect(claim_metadata[:organization_id]).to be_nil
      end
    end

    context 'when the identity is group SAML' do
      let(:identity) { build_stubbed(:identity, user: user, provider: 'group_saml', extern_uid: '12345') }

      it 'has no claim' do
        expect(identity.cells_claims_metadata).to be_empty
      end
    end
  end

  describe '.cells_claims_scope', feature_category: :cell do
    let_it_be(:github_identity) { create(:identity, provider: 'github', extern_uid: '12345') }
    let_it_be(:group_saml_identity) { create(:identity, :skip_validate, provider: 'group_saml', extern_uid: '12345') }
    let_it_be(:identity_without_extern_uid) { create(:identity, provider: 'github', extern_uid: nil) }
    let_it_be(:identity_with_empty_extern_uid) { create(:identity, provider: 'github', extern_uid: '') }

    it 'returns only the identities that can have a claim' do
      expect(described_class.cells_claims_scope).to contain_exactly(github_identity)
    end
  end

  describe '#handle_grpc_error', feature_category: :cell do
    let(:identity) { build(:identity) }

    it 'adds the message of the uniqueness validation when another cell holds the claim' do
      identity.handle_grpc_error(GRPC::AlreadyExists.new)

      expect(identity.errors.full_messages).to contain_exactly(
        "Extern uid has already been taken. " \
          "Please contact your administrator to generate a unique extern_uid / NameID")
    end

    it 'keeps the default message for another error' do
      identity.handle_grpc_error(GRPC::DeadlineExceeded.new)

      expect(identity.errors.full_messages).to contain_exactly('Request timed out. Please try again.')
    end
  end

  describe 'relations' do
    it { is_expected.to belong_to(:user).required }
  end

  describe 'fields' do
    it { is_expected.to respond_to(:provider) }
    it { is_expected.to respond_to(:extern_uid) }
  end

  describe 'validations' do
    let_it_be(:user) { create(:user) }

    context 'with existing user and provider' do
      before_all do
        create(:identity, provider: 'ldapmain', user_id: user.id)
      end

      it 'returns false for a duplicate entry' do
        identity = user.identities.build(provider: 'ldapmain', user_id: user.id)

        expect(identity.validate).to be_falsey
      end

      it 'returns true when a different provider is used' do
        identity = user.identities.build(provider: 'gitlab', user_id: user.id)

        expect(identity.validate).to be_truthy
      end
    end

    context 'with newly-created user' do
      it 'successfully validates even with a nil user_id' do
        identity = user.identities.build(provider: 'ldapmain')

        expect(identity.validate).to be_truthy
      end
    end
  end

  describe '#is_ldap?' do
    let(:ldap_identity) { build_stubbed(:identity, provider: 'ldapmain') }
    let(:other_identity) { build_stubbed(:identity, provider: 'twitter') }

    it 'returns true if it is a ldap identity' do
      expect(ldap_identity.ldap?).to be_truthy
    end

    it 'returns false if it is not a ldap identity' do
      expect(other_identity.ldap?).to be_falsey
    end
  end

  describe '.with_extern_uid' do
    context 'LDAP identity' do
      let!(:ldap_identity) { create(:identity, provider: 'ldapmain', extern_uid: 'uid=john smith,ou=people,dc=example,dc=com') }

      it 'finds the identity when the DN is formatted differently' do
        identity = described_class.with_extern_uid('ldapmain', 'uid=John Smith, ou=People, dc=example, dc=com').first

        expect(identity).to eq(ldap_identity)
      end
    end

    context 'any other provider' do
      let!(:test_entity) { create(:identity, provider: 'test_provider', extern_uid: 'test_uid') }

      it 'the extern_uid lookup is case insensitive' do
        identity = described_class.with_extern_uid('test_provider', 'TEST_UID').first

        expect(identity).to eq(test_entity)
      end
    end
  end

  describe '.with_any_extern_uid' do
    context 'provider with extern uid' do
      let!(:test_entity) { create(:identity, provider: 'test_provider', extern_uid: 'test_uid') }

      it 'finds any extern uids associated with a provider' do
        identity = described_class.with_any_extern_uid('test_provider').first

        expect(identity).to be_present
      end
    end

    context 'provider with nil extern uid' do
      let!(:nil_entity) { create(:identity, provider: 'nil_entity_provider', extern_uid: nil) }

      it 'has no results when there are no extern uids' do
        identity = described_class.with_any_extern_uid('nil_entity_provider').first

        expect(identity).to be_nil
      end
    end

    context 'no provider' do
      it 'has no results when there is no associated provider' do
        identity = described_class.with_any_extern_uid('nonexistent_provider').first

        expect(identity).to be_nil
      end
    end
  end

  context 'callbacks' do
    context 'before_save' do
      describe 'normalizes extern uid' do
        let_it_be_with_reload(:ldap_identity) { create(:identity, provider: 'ldapmain', extern_uid: 'uid=john smith,ou=people,dc=example,dc=com') }

        it 'if extern_uid changes' do
          expect(ldap_identity).not_to receive(:ensure_normalized_extern_uid)
          ldap_identity.save!
        end

        it 'if current_uid is nil' do
          expect(ldap_identity).to receive(:ensure_normalized_extern_uid)

          ldap_identity.update!(extern_uid: nil)

          expect(ldap_identity.extern_uid).to be_nil
        end

        it 'if extern_uid changed and not nil' do
          ldap_identity.update!(extern_uid: 'uid=john1,ou=PEOPLE,dc=example,dc=com')

          expect(ldap_identity.extern_uid).to eq 'uid=john1,ou=people,dc=example,dc=com'
        end
      end
    end

    context 'after_destroy' do
      let_it_be_with_reload(:user) { create(:user) }
      let(:ldap_identity) { create(:identity, provider: 'ldapmain', extern_uid: 'uid=john smith,ou=people,dc=example,dc=com', user: user) }
      let(:ldap_user_synced_attributes) { { provider: 'ldapmain', name_synced: true, email_synced: true } }
      let(:other_provider_user_synced_attributes) { { provider: 'other', name_synced: true, email_synced: true } }

      describe 'if user synced attributes metadada provider' do
        context 'matches the identity provider' do
          it 'removes the user synced attributes' do
            user.create_user_synced_attributes_metadata(ldap_user_synced_attributes)

            expect(user.user_synced_attributes_metadata.provider).to eq 'ldapmain'

            ldap_identity.destroy!

            expect(user.reload.user_synced_attributes_metadata).to be_nil
          end
        end

        context 'does not matche the identity provider' do
          it 'does not remove the user synced attributes' do
            user.create_user_synced_attributes_metadata(other_provider_user_synced_attributes)

            expect(user.user_synced_attributes_metadata.provider).to eq 'other'

            ldap_identity.destroy!

            expect(user.reload.user_synced_attributes_metadata.provider).to eq 'other'
          end
        end
      end
    end
  end
end
