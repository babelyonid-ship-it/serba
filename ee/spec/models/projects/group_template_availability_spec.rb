# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Projects::GroupTemplateAvailability, feature_category: :groups_and_projects do
  let(:group) { create(:group) }

  subject(:availability) { described_class.new(group) }

  describe '#group_project_template_available?' do
    subject { availability.group_project_template_available? }

    context 'when licensed' do
      before do
        stub_licensed_features(group_project_templates: true)
      end

      it 'returns true for licensed instance' do
        is_expected.to be true
      end

      context 'when in need of checking plan', :saas do
        before do
          allow(Gitlab::CurrentSettings.current_application_settings)
            .to receive(:should_check_namespace_plan?).and_return(true)
        end

        it 'returns true for groups in proper plan' do
          create(:gitlab_subscription, :ultimate, namespace: group)

          is_expected.to be true
        end

        it 'returns false for groups with group template already set but not in proper plan' do
          create(:namespace_template_setting, namespace: group,
            custom_project_templates_group_id: create(:group, parent: group).id)
          group.reload

          is_expected.to be false
        end
      end
    end

    context 'when unlicensed' do
      before do
        stub_licensed_features(group_project_templates: false)
      end

      it 'returns false for unlicensed instance' do
        is_expected.to be false
      end
    end
  end

  describe '#built_in_project_templates_enabled_available?' do
    subject { availability.built_in_project_templates_enabled_available? }

    context 'on GitLab.com', :saas do
      before do
        stub_licensed_features(built_in_project_templates_enabled: true)
        stub_application_setting_on_object(group, should_check_namespace_plan: true)
      end

      context 'on a proper plan' do
        before do
          create(:gitlab_subscription, :premium, namespace: group)
        end

        it 'returns true' do
          is_expected.to be true
        end
      end

      it 'returns false for groups not in a proper plan' do
        is_expected.to be false
      end

      context 'when the feature is unlicensed' do
        before do
          stub_licensed_features(built_in_project_templates_enabled: false)
        end

        it 'returns false' do
          create(:gitlab_subscription, :premium, namespace: group)

          is_expected.to be false
        end
      end
    end

    context 'on self-managed' do
      context 'when the feature is licensed' do
        before do
          stub_licensed_features(built_in_project_templates_enabled: true)
        end

        it 'returns true' do
          is_expected.to be true
        end
      end

      context 'when the feature is unlicensed' do
        before do
          stub_licensed_features(built_in_project_templates_enabled: false)
        end

        it 'returns false' do
          is_expected.to be false
        end
      end
    end
  end

  describe '#allow_built_in_project_templates?' do
    using RSpec::Parameterized::TableSyntax

    subject(:allow_built_in) { availability.allow_built_in_project_templates? }

    where(:available, :templates_enabled, :expected) do
      true  | true  | true
      true  | false | false
      false | false | true
      false | true  | true
    end

    with_them do
      before do
        allow(availability).to receive(:built_in_project_templates_enabled_available?).and_return(available)
        allow(group).to receive(:built_in_project_templates_enabled).and_return(templates_enabled)
      end

      it { is_expected.to eq(expected) }
    end
  end
end
