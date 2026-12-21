# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::GroupAllowedOauthApplication, feature_category: :ai_governance do
  let_it_be(:group) { create(:group) }

  describe 'associations' do
    it { is_expected.to belong_to(:group).required }
    it { is_expected.to belong_to(:oauth_application).class_name('Authn::OauthApplication').optional }
  end

  describe 'validations' do
    def error_for(allowed)
      allowed.validate
      allowed.errors[:base]
    end

    context 'with an OAuth application' do
      subject(:allowed) { create(:ai_group_allowed_oauth_application, group: group) }

      let(:cimd_application) do
        create(:oauth_application, :without_owner, organization: group.organization,
          cimd_url: 'https://client.example.com/oauth/client.json', confidential: false)
      end

      let(:dynamic_application) { create(:oauth_application, :dynamic, organization: group.organization) }
      let(:other_organization_application) do
        create(:oauth_application, :without_owner, organization: create(:organization))
      end

      let(:user_owned_application) { create(:oauth_application, organization: group.organization) }
      let(:other_group_application) { create(:oauth_application, :group_owned, organization: group.organization) }

      it { is_expected.to be_valid }

      it 'is invalid when the group already allows the application', :aggregate_failures do
        duplicate = build(:ai_group_allowed_oauth_application, group: group,
          oauth_application: allowed.oauth_application)

        expect(duplicate).not_to be_valid
        expect(duplicate.errors[:oauth_application_id]).to include(_('has already been taken'))
      end

      it 'is valid with an application the group owns' do
        allowed.oauth_application = create(:oauth_application, :group_owned, owner: group,
          organization: group.organization)

        expect(allowed).to be_valid
      end

      where(:case_name, :application, :message) do
        [
          ['a CIMD client', ref(:cimd_application), 'Allow a client metadata document client by its URL.'],
          ['a dynamically registered application', ref(:dynamic_application),
            'A dynamically registered OAuth application cannot be allowed.'],
          ['an application of another organization', ref(:other_organization_application),
            'The OAuth application must belong to the same organization as the group.'],
          ['a user-owned application', ref(:user_owned_application),
            'The OAuth application must be an instance application or belong to the top-level group itself.'],
          ['an application of another group', ref(:other_group_application),
            'The OAuth application must be an instance application or belong to the top-level group itself.']
        ]
      end

      with_them do
        it 'is invalid', :aggregate_failures do
          allowed.oauth_application = application

          expect(allowed).not_to be_valid
          expect(allowed.errors[:base]).to include(_(message))
        end
      end
    end

    context 'with a CIMD URL' do
      subject(:allowed) { create(:ai_group_allowed_oauth_application, :cimd_url, group: group) }

      it { is_expected.to be_valid }

      it 'is invalid when the group already allows the URL', :aggregate_failures do
        duplicate = build(:ai_group_allowed_oauth_application, :cimd_url, group: group, cimd_url: allowed.cimd_url)

        expect(duplicate).not_to be_valid
        expect(duplicate.errors[:cimd_url]).to include(_('has already been taken'))
      end

      it 'is valid when another group allows the same URL' do
        other = build(:ai_group_allowed_oauth_application, :cimd_url, cimd_url: allowed.cimd_url)

        expect(other).to be_valid
      end

      it 'is invalid without https', :aggregate_failures do
        allowed.cimd_url = 'http://client.example.com/oauth/client.json'

        expect(allowed).not_to be_valid
        expect(allowed.errors[:cimd_url]).to be_present
      end

      it 'is invalid when longer than an application CIMD URL can be', :aggregate_failures do
        allowed.cimd_url = "https://client.example.com/#{'a' * Authn::OauthApplication::CIMD_URL_MAX_BYTES}"

        expect(allowed).not_to be_valid
        expect(allowed.errors[:cimd_url]).to be_present
      end
    end

    it 'is invalid with both an OAuth application and a CIMD URL' do
      allowed = build(:ai_group_allowed_oauth_application, group: group,
        cimd_url: 'https://client.example.com/oauth/client.json')

      expect(error_for(allowed)).to include(_('Allow either an OAuth application or a client metadata document URL.'))
    end

    it 'is invalid with neither an OAuth application nor a CIMD URL' do
      allowed = build(:ai_group_allowed_oauth_application, group: group, oauth_application: nil)

      expect(error_for(allowed)).to include(_('Allow either an OAuth application or a client metadata document URL.'))
    end

    it 'is invalid for a subgroup' do
      allowed = build(:ai_group_allowed_oauth_application, group: create(:group, parent: group))

      expect(error_for(allowed)).to include(_('Only a top-level group can allow OAuth applications.'))
    end

    it 'stays valid after its OAuth application moves to another organization' do
      allowed = create(:ai_group_allowed_oauth_application, group: create(:group))
      allowed.oauth_application.update!(organization: create(:organization))

      expect(allowed.reload).to be_valid
    end

    it 'stays valid after its group moves under another group' do
      allowed = create(:ai_group_allowed_oauth_application, :cimd_url, group: create(:group))
      allowed.group.update!(parent: group)

      expect(allowed.reload).to be_valid
    end
  end
end
