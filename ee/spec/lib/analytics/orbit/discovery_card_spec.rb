# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Analytics::Orbit::DiscoveryCard, :experiment, feature_category: :knowledge_graph do
  let_it_be_with_reload(:group) { create(:group) }
  let_it_be_with_refind(:user) { create(:user, owner_of: group) }

  let(:today) { described_class::LAST_DAY - 1.day }
  let(:page) { :project_overview }
  let(:variant) { :candidate }
  let(:can_start_trial) { true }
  let(:state) { :trial_eligible }
  let(:account) { instance_double(Analytics::Orbit::Billing::GroupAccount) }
  let(:access) do
    Analytics::Orbit::Access.new(state: state, reason: nil, turn_on_denial_reason: nil, trial: nil)
  end

  around do |example|
    travel_to(today) { example.run }
  end

  before do
    stub_saas_features(gitlab_com_subscriptions: true)
    stub_experiments(orbit_discovery_card: variant)
    stub_ability(user, group, start_orbit_trial: can_start_trial)
    allow(Analytics::Orbit::Billing).to receive(:account_for).with(group).and_return(account)
    allow(account).to receive(:access).with(group: group, current_user: user).and_return(access)
  end

  describe '#possible?' do
    subject(:possible) { described_class.new(group: group, user: user, page: page).possible? }

    it 'is true without reading the trial status or entering the experiment' do
      expect(possible).to be(true)
      expect(account).not_to have_received(:access)
      expect_no_snowplow_event
    end

    it 'takes the page as text, as the browser sends it' do
      expect(described_class.new(group: group, user: user, page: 'project_overview').possible?).to be(true)
    end

    context 'when the user cannot start the trial' do
      let(:can_start_trial) { false }

      it { is_expected.to be(false) }
    end

    context 'when the experiment is off' do
      before do
        allow_next_instance_of(OrbitDiscoveryCardExperiment) do |card|
          allow(card).to receive(:enabled?).and_return(false)
        end
      end

      it { is_expected.to be(false) }
    end

    context 'on a page the card is not built for' do
      let(:page) { :group_overview }

      it { is_expected.to be(false) }
    end
  end

  describe '#experiment_context' do
    it 'gives the browser what its events need to be joined with the assignment' do
      card = described_class.new(group: group, user: user, page: page)

      expect(card.experiment_context).to include(variant: 'candidate', experiment: 'orbit_discovery_card')
      expect(card.experiment_context).to have_key(:key)
    end

    context 'when the card is not shown' do
      let(:variant) { :control }

      it 'gives nothing' do
        expect(described_class.new(group: group, user: user, page: page).experiment_context).to be_nil
      end
    end
  end

  describe '#show?' do
    subject(:show) { described_class.new(group: group, user: user, page: page).show? }

    shared_examples 'a group outside the experiment' do
      it 'does not show the card or enter the experiment' do
        expect(show).to be(false)
        expect_no_snowplow_event
      end
    end

    shared_examples 'a check that does not read the trial status' do
      it_behaves_like 'a group outside the experiment'

      it 'does not read the trial status' do
        show

        expect(account).not_to have_received(:access)
      end
    end

    context 'when the trial is offered and the group is in the candidate half' do
      it 'shows the card and records where it rendered' do
        expect(experiment(:orbit_discovery_card)).to track(:render, user: user, label: 'project_overview')
          .on_next_instance.with_context(namespace: group).for(:candidate)

        expect(show).to be(true)
      end
    end

    context 'when the card is asked about more than once' do
      it 'records the render once' do
        card = described_class.new(group: group, user: user, page: page)

        2.times { card.show? }
        card.experiment_context

        expect(Gitlab::Tracking).to have_received(:event).with('orbit_discovery_card', :render, any_args).once
      end
    end

    context 'when the group is in the control half' do
      let(:variant) { :control }

      it 'does not show the card but records where it would render' do
        expect(experiment(:orbit_discovery_card)).to track(:render, user: user, label: 'project_overview')
          .on_next_instance.with_context(namespace: group).for(:control)

        expect(show).to be(false)
      end
    end

    context 'when the group is a subgroup' do
      let_it_be(:subgroup) { create(:group, parent: group) }

      subject(:show) { described_class.new(group: subgroup, user: user, page: page).show? }

      it 'decides for the top-level group' do
        expect(show).to be(true)
      end
    end

    context 'when not on GitLab.com' do
      before do
        stub_saas_features(gitlab_com_subscriptions: false)
      end

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when the experiment is past its last day' do
      let(:today) { described_class::LAST_DAY + 1.day }

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'on the last day of the experiment' do
      let(:today) { described_class::LAST_DAY }

      it { is_expected.to be(true) }
    end

    context 'when the experiment is off' do
      before do
        allow_next_instance_of(OrbitDiscoveryCardExperiment) do |card|
          allow(card).to receive(:enabled?).and_return(false)
        end
      end

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when the page is turned off' do
      before do
        stub_feature_flags(orbit_discovery_card_project_overview: false)
      end

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'on a page the card is not built for' do
      let(:page) { :group_overview }

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'without a user' do
      let(:user) { nil }

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when the project is in a personal namespace' do
      let_it_be(:personal_namespace) { create(:user_namespace) }

      subject(:show) { described_class.new(group: personal_namespace, user: user, page: page).show? }

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when the user cannot start the trial' do
      let(:can_start_trial) { false }

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when the user can start the trial without being an Owner, as an administrator does', :enable_admin_mode do
      let_it_be(:user) { create(:admin) }

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when the user dismissed the card' do
      before do
        create(:callout, user: user, feature_name: described_class::CALLOUT)
      end

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when GitLab Orbit is on for the group' do
      before do
        create(:knowledge_graph_enabled_namespace, namespace: group)
      end

      it_behaves_like 'a check that does not read the trial status'
    end

    context 'when the group had a trial' do
      before do
        create(:orbit_namespace_enrollment, namespace: group, trial_ended_at: 1.day.ago)
      end

      it_behaves_like 'a check that does not read the trial status'
    end

    %i[trial_active trial_ended trial_not_eligible trial_status_unavailable licensed unlicensed].each do |other|
      context "when the access state is #{other}" do
        let(:state) { other }

        it_behaves_like 'a group outside the experiment'
      end
    end

    context 'when the page is loaded again', :use_clean_rails_memory_store_caching do
      def show_again
        described_class.new(group: group, user: user, page: page).show?
      end

      it 'reads the trial status once' do
        expect(show).to be(true)
        expect(show_again).to be(true)

        expect(account).to have_received(:access).once
      end

      context 'when CustomersDot does not answer' do
        let(:state) { :trial_status_unavailable }

        it 'does not ask again on the next load' do
          expect(show).to be(false)
          expect(show_again).to be(false)

          expect(account).to have_received(:access).once
        end
      end

      it 'reads the trial status again after a while' do
        show

        travel_to(today + described_class::TRIAL_OFFER_TTL + 1.second)
        show_again

        expect(account).to have_received(:access).twice
      end
    end
  end

  context 'when a later event is recorded, only for a group that entered the experiment' do
    let(:assigned) { instance_double(OrbitDiscoveryCardExperiment, track: nil) }

    def stub_assigned_experiment(namespace)
      allow_next_instance_of(described_class) do |card|
        allow(card).to receive(:experiment)
          .with(:orbit_discovery_card, namespace: namespace, only_assigned: true).and_return(assigned)
      end
    end

    shared_examples 'an event that is recorded only while the experiment runs' do
      context 'when not on GitLab.com' do
        before do
          stub_saas_features(gitlab_com_subscriptions: false)
        end

        it 'does not look the group up in the experiment' do
          expect(described_class).not_to receive(:new)

          record
        end
      end

      context 'when the experiment is past its last day' do
        let(:today) { described_class::LAST_DAY + 1.day }

        it 'does not look the group up in the experiment' do
          expect(described_class).not_to receive(:new)

          record
        end
      end
    end

    describe '.track_turned_on' do
      subject(:record) { described_class.track_turned_on(group, user) }

      it 'records that the group turned GitLab Orbit on' do
        stub_assigned_experiment(group)

        record

        expect(assigned).to have_received(:track).with(:turn_on_orbit, user: user)
      end

      it_behaves_like 'an event that is recorded only while the experiment runs'
    end

    describe '.track_settings_opened' do
      subject(:record) { described_class.track_settings_opened(group, user) }

      it 'records the visit for the group' do
        stub_assigned_experiment(group)

        record

        expect(assigned).to have_received(:track).once.with(:open_orbit_page, user: user, label: 'group_settings')
      end

      it_behaves_like 'an event that is recorded only while the experiment runs'
    end
  end

  it 'records nothing for a group that is not in the experiment' do
    described_class.track_turned_on(group, user)

    expect_no_snowplow_event
  end
end
