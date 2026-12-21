# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::DuoWorkflows::CheckoutCodeReview, feature_category: :duo_agent_platform do
  let_it_be(:user) { create(:user) }
  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, group: group) }

  let(:standard_available) { true }

  before do
    allow(::Gitlab::Duo::CodeReview).to receive(:standard_available?).and_return(false)
    allow(::Gitlab::Duo::CodeReview).to receive(:standard_available?)
      .with(project: project).and_return(standard_available)
  end

  describe '.advertised?' do
    subject(:advertised) { described_class.advertised?(user: user, project: project) }

    it { is_expected.to be(true) }

    context 'when duo_cli_checkout_review is disabled' do
      before do
        stub_feature_flags(duo_cli_checkout_review: false)
      end

      it { is_expected.to be(false) }
    end

    context 'when duo_cli_checkout_review is enabled only for the user' do
      before do
        stub_feature_flags(duo_cli_checkout_review: user)
      end

      it { is_expected.to be(true) }
    end

    context 'when duo_cli_checkout_review is enabled only for another user' do
      before do
        stub_feature_flags(duo_cli_checkout_review: create(:user))
      end

      it { is_expected.to be(false) }
    end

    context 'when duo_cli_first_party_tools is disabled' do
      before do
        stub_feature_flags(duo_cli_first_party_tools: false)
      end

      it { is_expected.to be(false) }
    end

    context 'when duo_cli_first_party_tools is enabled only for the top-level group of the project' do
      before do
        stub_feature_flags(duo_cli_first_party_tools: group)
      end

      it { is_expected.to be(true) }
    end

    context 'when duo_cli_first_party_tools is enabled only for another group' do
      before do
        stub_feature_flags(duo_cli_first_party_tools: create(:group))
      end

      it { is_expected.to be(false) }
    end

    context 'when a group rule denies the review tool in local sessions' do
      before do
        create(:ai_tool_rule, namespace: group, tool_name: described_class::REVIEW_TOOL_NAME, local_access: :deny)
      end

      it { is_expected.to be(false) }
    end

    context 'when a project rule denies the review tool in local sessions' do
      before do
        create(:ai_tool_rule, namespace: group, project: project, tool_name: described_class::REVIEW_TOOL_NAME,
          local_access: :deny)
      end

      it { is_expected.to be(false) }
    end

    context 'when a rule for another project denies the review tool in local sessions' do
      before do
        create(:ai_tool_rule, namespace: group, project: create(:project, group: group),
          tool_name: described_class::REVIEW_TOOL_NAME, local_access: :deny)
      end

      it { is_expected.to be(true) }
    end

    context 'when a group rule denies the review tool only in web sessions' do
      before do
        create(:ai_tool_rule, namespace: group, tool_name: described_class::REVIEW_TOOL_NAME, web_access: :deny)
      end

      it { is_expected.to be(true) }
    end

    context 'when a group rule asks for approval of the review tool in local sessions' do
      before do
        create(:ai_tool_rule, namespace: group, tool_name: described_class::REVIEW_TOOL_NAME, local_access: :ask)
      end

      it { is_expected.to be(true) }
    end

    context 'when another group pays for the user', :saas_gitlab_com_subscriptions do
      let_it_be(:paying) { create(:group) }

      before do
        allow(::Ai::UserAuthorizer).to receive(:for).with(user)
          .and_return(instance_double(::Ai::UserAuthorizer, governing_namespace: paying))
      end

      it { is_expected.to be(true) }

      context 'when duo_cli_first_party_tools is enabled only for the paying group' do
        before do
          stub_feature_flags(duo_cli_first_party_tools: paying)
        end

        it { is_expected.to be(false) }
      end

      context 'when the paying group denies the review tool in local sessions' do
        before do
          create(:ai_tool_rule, namespace: paying, tool_name: described_class::REVIEW_TOOL_NAME, local_access: :deny)
        end

        it { is_expected.to be(false) }

        context 'when local tool governance is off for the top-level group of the project' do
          before do
            stub_feature_flags(duo_workflow_local_tool_governance: paying)
          end

          it { is_expected.to be(true) }
        end

        context 'when duo_tool_governance_paying_group is disabled' do
          before do
            stub_feature_flags(duo_tool_governance_paying_group: false)
          end

          it { is_expected.to be(true) }
        end
      end
    end

    context 'when Standard code review is unavailable for the project' do
      let(:standard_available) { false }

      it { is_expected.to be(false) }
    end

    context 'when there is no project' do
      subject(:advertised) { described_class.advertised?(user: user, project: nil) }

      it { is_expected.to be(false) }
    end
  end

  describe '.tool_verdict' do
    subject(:tool_verdict) { described_class.tool_verdict(user: user, project: project) }

    it { is_expected.to eq('allow') }

    context 'when a group rule asks for approval of the review tool in local sessions' do
      before do
        create(:ai_tool_rule, namespace: group, tool_name: described_class::REVIEW_TOOL_NAME, local_access: :ask)
      end

      it { is_expected.to eq('ask') }
    end

    context 'when a group rule denies the review tool in local sessions' do
      before do
        create(:ai_tool_rule, namespace: group, tool_name: described_class::REVIEW_TOOL_NAME, local_access: :deny)
      end

      it { is_expected.to be_nil }
    end

    context 'when the paying group asks for approval and the group of the project allows the review tool',
      :saas_gitlab_com_subscriptions do
      let_it_be(:paying) { create(:group) }

      before do
        allow(::Ai::UserAuthorizer).to receive(:for).with(user)
          .and_return(instance_double(::Ai::UserAuthorizer, governing_namespace: paying))
        create(:ai_tool_rule, namespace: group, tool_name: described_class::REVIEW_TOOL_NAME, local_access: :allow)
        create(:ai_tool_rule, namespace: paying, tool_name: described_class::REVIEW_TOOL_NAME, local_access: :ask)
      end

      it { is_expected.to eq('ask') }
    end

    context 'when the tool rules cannot be resolved' do
      before do
        allow(::Ai::ToolRules::ResolutionService).to receive(:session_payload).and_return(nil)
      end

      it { is_expected.to be_nil }
    end

    context 'when duo_cli_checkout_review is disabled' do
      before do
        stub_feature_flags(duo_cli_checkout_review: false)
      end

      it { is_expected.to be_nil }
    end

    context 'when Standard code review is unavailable for the project' do
      let(:standard_available) { false }

      it { is_expected.to be_nil }
    end

    context 'when there is no project' do
      subject(:tool_verdict) { described_class.tool_verdict(user: user, project: nil) }

      it { is_expected.to be_nil }
    end
  end
end
