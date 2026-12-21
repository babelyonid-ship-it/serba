# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::ModelBoundary::LevelAccess, feature_category: :ai_abstraction_layer do
  include_context 'with an instance licensed to configure AI models'
  before do
    stub_feature_flags(model_boundary: true)
  end

  let_it_be(:group) { create(:group, :private) }
  let_it_be(:subgroup) { create(:group, :private, parent: group) }
  let_it_be(:project) { create(:project, :private, group: subgroup) }
  let_it_be(:owner) { create(:user, owner_of: group) }
  let_it_be(:developer) { create(:user, developer_of: group) }
  let_it_be(:maintainer) { create(:user, maintainer_of: project) }
  let_it_be(:outsider) { create(:user) }
  let_it_be(:admin) { create(:admin) }
  let_it_be(:user_namespace) { create(:namespace) }

  def access(user, full_path: nil, instance: nil, save: false)
    described_class.new(user, full_path: full_path, instance: instance, save: save)
  end

  describe '#authorized_level' do
    it 'returns the group a group owner names, at the root and in a subgroup' do
      expect(access(owner, full_path: group.full_path).authorized_level).to eq(group)
      expect(access(owner, full_path: subgroup.full_path).authorized_level).to eq(subgroup)
    end

    it 'returns the project a maintainer names' do
      expect(access(maintainer, full_path: project.full_path).authorized_level).to eq(project)
    end

    it 'refuses a developer a group or project' do
      [group, project].each do |level|
        expect { access(developer, full_path: level.full_path).authorized_level }
          .to raise_error(described_class::Unavailable)
      end
    end

    it 'refuses a maintainer reading the project\'s groups' do
      expect { access(maintainer, full_path: subgroup.full_path).authorized_level }
        .to raise_error(described_class::Unavailable)
    end

    context 'with a public group and project' do
      let_it_be(:public_group) { create(:group, :public) }
      let_it_be(:public_project) { create(:project, :public, group: public_group) }

      it 'refuses an anonymous visitor and a signed-in user who is not a member' do
        [public_group, public_project].each do |level|
          [nil, outsider].each do |user|
            expect { access(user, full_path: level.full_path).authorized_level }
              .to raise_error(described_class::Unavailable)
          end
        end
      end
    end

    it 'refuses a user who cannot see the group' do
      expect { access(outsider, full_path: group.full_path).authorized_level }
        .to raise_error(described_class::Unavailable)
    end

    it 'refuses a path that does not exist and a path that is not a group or project' do
      expect { access(owner, full_path: 'nowhere').authorized_level }.to raise_error(described_class::Unavailable)
      expect { access(owner, full_path: user_namespace.full_path).authorized_level }
        .to raise_error(described_class::Unavailable)
    end

    it 'refuses everyone when the model_boundary flag is off' do
      stub_feature_flags(model_boundary: false)

      expect { access(owner, full_path: group.full_path).authorized_level }.to raise_error(described_class::Unavailable)
      expect { access(admin, instance: true).authorized_level }.to raise_error(described_class::Unavailable)
    end

    it 'checks the flag on the top-level group, or on the instance', :enable_admin_mode do
      stub_feature_flags(model_boundary: group)
      other_group = create(:group, :private)
      other_group.add_owner(owner)

      expect(access(owner, full_path: subgroup.full_path).authorized_level).to eq(subgroup)
      expect(access(maintainer, full_path: project.full_path).authorized_level).to eq(project)
      expect { access(owner, full_path: other_group.full_path).authorized_level }
        .to raise_error(described_class::Unavailable)
      expect { access(admin, instance: true).authorized_level }.to raise_error(described_class::Unavailable)
    end

    it 'requires exactly one of fullPath and instance' do
      expect { access(admin).authorized_level }.to raise_error(described_class::InvalidTarget)
      expect { access(admin, full_path: group.full_path, instance: true).authorized_level }
        .to raise_error(described_class::InvalidTarget)
    end

    context 'on a self-managed instance' do
      it 'returns the instance for an administrator with the licence and add-on, to read and to save',
        :enable_admin_mode do
        expect(access(admin, instance: true).authorized_level).to eq(Ai::ModelBoundary::INSTANCE_LEVEL)
        expect(access(admin, instance: true, save: true).authorized_level).to eq(Ai::ModelBoundary::INSTANCE_LEVEL)
      end

      it 'lets an administrator who can only read the AI model settings read the instance, not save it',
        :enable_admin_mode do
        stub_ability(admin, :global, update_ai_feature_setting: false)

        expect(access(admin, instance: true).authorized_level).to eq(Ai::ModelBoundary::INSTANCE_LEVEL)
        expect { access(admin, instance: true, save: true).authorized_level }
          .to raise_error(described_class::Unavailable)
      end

      it 'refuses an administrator without the self_hosted_models licence', :enable_admin_mode do
        stub_licensed_features(self_hosted_models: false)

        expect { access(admin, instance: true).authorized_level }.to raise_error(described_class::Unavailable)
      end

      it 'needs a Duo add-on for an administrator on an offline cloud licence', :enable_admin_mode do
        create(:license, data: build(:gitlab_license, :offline).export)

        expect(access(admin, instance: true).authorized_level).to eq(Ai::ModelBoundary::INSTANCE_LEVEL)

        GitlabSubscriptions::AddOnPurchase.delete_all

        expect { access(admin, instance: true).authorized_level }.to raise_error(described_class::Unavailable)
      end

      it 'still returns a group without the licence or add-on' do
        stub_licensed_features(self_hosted_models: false)
        GitlabSubscriptions::AddOnPurchase.delete_all

        expect(access(owner, full_path: group.full_path).authorized_level).to eq(group)
      end

      it 'refuses an anonymous visitor' do
        expect { access(nil, instance: true).authorized_level }.to raise_error(described_class::Unavailable)
      end

      it 'refuses a user who is not an administrator' do
        expect { access(owner, instance: true).authorized_level }.to raise_error(described_class::Unavailable)
      end
    end

    context 'on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: true)
      end

      it 'refuses the instance level with an error that says why', :enable_admin_mode do
        expect { access(admin, instance: true).authorized_level }
          .to raise_error(described_class::InvalidTarget, /no instance-level model boundary/)
      end

      it 'says why even when the flag is enabled only for a top-level group', :enable_admin_mode do
        stub_feature_flags(model_boundary: group)

        expect { access(admin, instance: true).authorized_level }
          .to raise_error(described_class::InvalidTarget, /no instance-level model boundary/)
      end

      it 'still returns a group' do
        expect(access(owner, full_path: group.full_path).authorized_level).to eq(group)
      end
    end
  end

  describe '.top_level_page?' do
    context 'on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: true)
        stub_licensed_features(code_suggestions: true)
        create(:gitlab_subscription_add_on_purchase, quantity: 50, namespace: group,
          add_on: create(:gitlab_subscription_add_on))
      end

      it 'lets the owner of a root group open its page' do
        expect(described_class.top_level_page?(owner, group)).to be(true)
      end

      it 'refuses a subgroup' do
        expect(described_class.top_level_page?(owner, subgroup)).to be(false)
      end

      it 'refuses a developer' do
        expect(described_class.top_level_page?(developer, group)).to be(false)
      end

      it 'refuses the owner with the flag off' do
        stub_feature_flags(model_boundary: false)

        expect(described_class.top_level_page?(owner, group)).to be(false)
      end

      it 'refuses a group that cannot open GitLab Duo settings' do
        stub_licensed_features(code_suggestions: false)

        expect(described_class.top_level_page?(owner, group)).to be(false)
      end
    end

    it 'refuses a group when not on GitLab.com' do
      expect(described_class.top_level_page?(owner, group)).to be(false)
    end
  end
end
