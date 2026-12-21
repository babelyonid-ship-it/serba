# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Issuable::Callbacks::Labels, feature_category: :team_planning do
  using RSpec::Parameterized::TableSyntax

  let_it_be(:group) { create(:group) }
  let_it_be(:project) { create(:project, :private, group: group) }
  let_it_be(:labels) { create_list(:label, 4, project: project) }
  let_it_be(:archived_label) { create(:label, :archived, project: project) }
  let_it_be(:another_archived_label) { create(:label, :archived, project: project) }
  let_it_be(:reporter) { create(:user, reporter_of: project) }

  let(:existing_labels) { [] }
  let(:issuable) { create(:issue, project: project, labels: existing_labels) }
  let(:current_user) { reporter }
  let(:params) { { add_label_ids: [labels.first.id] } }
  let(:callback) { described_class.new(issuable: issuable, current_user: current_user, params: params) }

  subject(:apply_labels) { callback.after_initialize }

  describe '#after_initialize' do
    it "sets the issuable's labels" do
      expect { apply_labels }.to change { issuable.label_ids }.from([]).to([labels.first.id])
    end

    it "does not query the namespace for each added label" do
      control_issue, issue = create_list(:issue, 2, project: project)

      control = ActiveRecord::QueryRecorder.new do
        described_class.new(issuable: control_issue, current_user: current_user, params: params).after_initialize
      end

      expect do
        described_class.new(issuable: issue, current_user: current_user, params: { add_label_ids: labels.map(&:id) })
          .after_initialize
      end.not_to exceed_query_limit(control).for_query(/FROM (find_namespaces_by_id|"namespaces")/)
    end

    describe 'removing labels by title' do
      let_it_be(:twin_project_label) { create(:label, project: project, title: 'twin') }
      let_it_be(:twin_group_label) { create(:group_label, group: group, title: 'twin') }

      context 'when the issuable has the project label' do
        let(:existing_labels) { [labels.first, twin_project_label] }
        let(:params) { { remove_labels: ['twin'] } }

        it 'removes the project label' do
          apply_labels

          expect(issuable.reload.label_ids).to contain_exactly(labels.first.id)
        end
      end

      context 'when the issuable has the group label' do
        let(:existing_labels) { [labels.first, twin_group_label] }
        let(:params) { { remove_labels: ['twin'] } }

        it 'removes the group label' do
          apply_labels

          expect(issuable.reload.label_ids).to contain_exactly(labels.first.id)
        end
      end

      context 'when the issuable has both labels' do
        let(:existing_labels) { [labels.first, twin_project_label, twin_group_label] }
        let(:params) { { remove_labels: 'twin' } }

        it 'removes both labels' do
          apply_labels

          expect(issuable.reload.label_ids).to contain_exactly(labels.first.id)
        end
      end

      context 'when the title does not exist' do
        let(:existing_labels) { [labels.first] }
        let(:params) { { remove_labels: ['missing'] } }

        it 'does not create a label or change the labels' do
          expect { apply_labels }.not_to change { Label.count }

          expect(issuable.reload.label_ids).to contain_exactly(labels.first.id)
        end
      end
    end

    describe 'archived labels' do
      context 'with add_label_ids' do
        let(:params) { { add_label_ids: [labels.first.id, archived_label.id] } }

        it 'adds active labels and rejects archived labels' do
          apply_labels

          expect(issuable.reload.labels).to contain_exactly(labels.first)
        end
      end

      context 'with add_labels' do
        let(:params) { { add_labels: [labels.first.title, archived_label.title] } }

        it 'adds active labels and rejects archived labels' do
          apply_labels

          expect(issuable.reload.labels).to contain_exactly(labels.first)
        end

        context 'when a new label title fails validation' do
          let(:params) { { add_labels: [labels.first.title, 'a' * 256] } }

          it 'adds only the valid label' do
            apply_labels

            expect(issuable.reload.labels).to contain_exactly(labels.first)
          end
        end
      end

      context 'with label_ids' do
        let(:existing_labels) { [labels.first, archived_label] }
        let(:params) do
          { label_ids: [archived_label.id, labels.second.id, another_archived_label.id] }
        end

        it 'replaces active labels, preserves existing archived labels, and rejects new archived labels' do
          apply_labels

          expect(issuable.reload.labels).to contain_exactly(archived_label, labels.second)
        end
      end

      context 'with remove_label_ids' do
        let(:existing_labels) { [labels.first, archived_label] }
        let(:params) { { remove_label_ids: [archived_label.id] } }

        it 'removes existing archived labels' do
          apply_labels

          expect(issuable.reload.labels).to contain_exactly(labels.first)
        end
      end

      context 'with add_label_ids and remove_label_ids' do
        let(:existing_labels) { [archived_label] }
        let(:params) do
          { add_label_ids: [labels.first.id], remove_label_ids: [archived_label.id] }
        end

        it 'removes the archived label and adds the active label' do
          apply_labels

          expect(issuable.reload.labels).to contain_exactly(labels.first)
        end
      end

      context 'when creating an issuable' do
        let(:issuable) { build(:issue, project: project, author: current_user) }
        let(:params) { { label_ids: [labels.first.id, archived_label.id] } }

        it 'adds active labels and rejects archived labels' do
          apply_labels

          expect(issuable.labels).to contain_exactly(labels.first)
        end
      end

      context 'with locked labels on a merged merge request' do
        let_it_be(:developer) { create(:user, developer_of: project) }
        let_it_be(:archived_locked_label) do
          create(:label, :archived, project: project, lock_on_merge: true)
        end

        let(:current_user) { developer }
        let(:issuable) do
          create(:merge_request, :merged, source_project: project, target_project: project, labels: existing_labels)
        end

        context 'when the archived locked label is newly requested' do
          let(:existing_labels) { [labels.first] }
          let(:params) { { add_label_ids: [archived_locked_label.id] } }

          it 'does not add it' do
            expect(Ability.allowed?(current_user, :set_merge_request_metadata, issuable)).to be(true)
            expect(issuable.supports_lock_on_merge?).to be(true)

            apply_labels

            expect(issuable.reload.labels).to contain_exactly(labels.first)
          end
        end

        context 'when the archived locked label already exists' do
          let(:existing_labels) { [archived_locked_label] }
          let(:params) { { add_label_ids: [labels.first.id] } }

          it 'preserves it and adds an active label' do
            expect(Ability.allowed?(current_user, :set_merge_request_metadata, issuable)).to be(true)
            expect(issuable.supports_lock_on_merge?).to be(true)

            apply_labels

            expect(issuable.reload.labels).to contain_exactly(archived_locked_label, labels.first)
          end
        end

        context 'when removal of the existing archived locked label is requested' do
          let(:existing_labels) { [archived_locked_label, labels.first] }
          let(:params) { { remove_label_ids: [archived_locked_label.id] } }

          it 'restores it' do
            expect(Ability.allowed?(current_user, :set_merge_request_metadata, issuable)).to be(true)
            expect(issuable.supports_lock_on_merge?).to be(true)

            apply_labels

            expect(issuable.reload.labels).to contain_exactly(archived_locked_label, labels.first)
          end
        end
      end
    end

    describe 'labels limit' do
      before do
        stub_const('Issuable::MAX_NUMBER_OF_LABELS', 2)
      end

      context 'when the titles sent are within the limit' do
        let(:params) { { add_labels: 'one, two' } }

        it 'creates the labels without looking them up first', :aggregate_failures do
          expect_next_instance_of(::Labels::AvailableLabelsService) do |service|
            expect(service).not_to receive(:missing_titles)
          end

          expect { apply_labels }.to change { project.labels.count }.by(2)

          expect(issuable.reload.labels.map(&:title)).to contain_exactly('one', 'two')
        end
      end

      context 'when adding labels within the limit' do
        let(:params) { { add_label_ids: labels.first(2).map(&:id) } }

        it 'sets the labels' do
          expect { apply_labels }.to change { issuable.label_ids.size }.from(0).to(2)
        end
      end

      context 'when an archived label would otherwise exceed the limit' do
        let(:existing_labels) { labels.first(2) }
        let(:params) { { add_labels: archived_label.title } }

        it 'rejects the archived label before validating the limit' do
          expect { apply_labels }.not_to raise_error

          expect(issuable.reload.labels).to match_array(existing_labels)
        end
      end

      context 'when adding labels past the limit' do
        let(:params) { { add_label_ids: labels.first(3).map(&:id) } }

        it 'raises an error and does not persist any label links' do
          expect { apply_labels }.to raise_error(
            Issuable::Callbacks::Base::Error, /Cannot add more than 2 labels/
          )

          expect(issuable.reload.label_ids).to be_empty
        end
      end

      context 'when the new titles alone are past the limit' do
        let(:params) { { add_labels: 'one, two, three' } }

        it 'raises an error before creating any label', :aggregate_failures do
          expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error, /Cannot add more than 2 labels/)

          expect(project.labels.pluck(:title)).not_to include('one', 'two', 'three')
          expect(issuable.reload.label_ids).to be_empty
        end

        context 'when labels are removed in the same request' do
          let(:existing_labels) { labels.first(2) }
          let(:params) { { add_labels: 'one, two, three', remove_labels: labels.first.title } }

          it 'still raises an error before creating any label', :aggregate_failures do
            expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error)

            expect(project.labels.pluck(:title)).not_to include('one', 'two', 'three')
          end
        end

        context 'when replacing the labels' do
          let(:existing_labels) { labels.first(2) }
          let(:params) { { labels: 'one, two, three' } }

          it 'raises an error before creating any label', :aggregate_failures do
            expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error)

            expect(project.labels.pluck(:title)).not_to include('one', 'two', 'three')
          end
        end
      end

      context 'when the existing labels and a new title are past the limit' do
        let(:existing_labels) { labels.first(2) }
        let(:params) { { add_labels: 'one' } }

        it 'creates the label and leaves the rejection to the final check', :aggregate_failures do
          expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error)

          expect(project.labels.pluck(:title)).to include('one')
          expect(issuable.reload.label_ids).to match_array(existing_labels.map(&:id))
        end
      end

      context 'when replacing the labels with new titles within the limit' do
        let(:existing_labels) { labels.first(2) }
        let(:params) { { labels: 'one, two' } }

        it 'creates the labels and sets them', :aggregate_failures do
          expect { apply_labels }.to change { project.labels.count }.by(2)

          expect(issuable.reload.labels.map(&:title)).to contain_exactly('one', 'two')
        end
      end

      context 'when ids are sent together with more new titles than the limit' do
        where(:id_param, :title_param) do
          :label_ids     | :labels
          :add_label_ids | :add_labels
        end

        with_them do
          let(:params) { { id_param => [labels.first.id], title_param => 'one, two, three' } }

          it 'ignores the titles and applies the ids', :aggregate_failures do
            expect { apply_labels }.not_to change { project.labels.count }

            expect(issuable.reload.label_ids).to eq([labels.first.id])
          end
        end
      end

      context 'when the user cannot create labels' do
        let(:params) { { add_labels: 'one, two, three' } }

        before do
          stub_ability(reporter, project, create_label: false)
        end

        it 'ignores the titles instead of raising', :aggregate_failures do
          expect { apply_labels }.not_to raise_error

          expect(issuable.reload.label_ids).to be_empty
        end
      end

      context 'when the issuable is already over the limit' do
        let(:issuable) { create(:issue, project: project, labels: labels.first(3)) }

        context 'when adding another label' do
          let(:params) { { add_label_ids: [labels.last.id] } }

          it 'raises an error' do
            expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error)
          end
        end

        context 'when removing a label' do
          let(:params) { { remove_label_ids: [labels.first.id] } }

          it 'allows the removal' do
            expect { apply_labels }.to change { issuable.label_ids.size }.from(3).to(2)
          end
        end

        context 'when replacing with a smaller over-limit set' do
          let(:params) { { label_ids: labels.first(3).map(&:id) } }

          it 'allows the change' do
            expect { apply_labels }.not_to raise_error
          end
        end

        context 'when adding more new titles than the limit' do
          let(:params) { { add_labels: 'one, two, three' } }

          it 'raises an error before creating any label', :aggregate_failures do
            expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error)

            expect(project.labels.pluck(:title)).not_to include('one', 'two', 'three')
          end
        end

        context 'when removing labels while adding more new titles than the limit' do
          let(:issuable) { create(:issue, project: project, labels: labels) }
          let(:params) { { add_labels: 'one, two, three', remove_label_ids: labels.map(&:id) } }

          it 'raises an error although the final check would let the item shrink', :aggregate_failures do
            expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error)

            expect(project.labels.pluck(:title)).not_to include('one', 'two', 'three')
            expect(issuable.reload.label_ids).to match_array(labels.map(&:id))
          end
        end

        context 'when replacing with as many new titles as the current labels' do
          let(:params) { { labels: 'one, two, three' } }

          it 'creates the labels and sets them', :aggregate_failures do
            expect { apply_labels }.to change { project.labels.count }.by(3)

            expect(issuable.reload.labels.map(&:title)).to contain_exactly('one', 'two', 'three')
          end
        end
      end

      context 'when the issuable is a work item' do
        let(:issuable) { create(:work_item, :task, project: project) }
        let(:params) { { add_label_ids: labels.first(3).map(&:id) } }

        it 'raises an error' do
          expect { apply_labels }.to raise_error(Issuable::Callbacks::Base::Error)
        end
      end

      context 'when the issuable is a merge request' do
        let_it_be(:developer) { create(:user, developer_of: project) }

        let(:issuable) { create(:merge_request, source_project: project) }
        let(:current_user) { developer }
        let(:params) { { add_label_ids: labels.first(3).map(&:id) } }

        it 'raises an error naming the merge request and does not persist any label links' do
          expect { apply_labels }.to raise_error(
            Issuable::Callbacks::Base::Error, 'Cannot add more than 2 labels to a merge request.'
          )

          expect(issuable.reload.label_ids).to be_empty
        end

        context 'when the limit_labels_per_merge_request feature flag is disabled' do
          before do
            stub_feature_flags(limit_labels_per_merge_request: false)
          end

          it 'does not enforce the limit' do
            expect { apply_labels }.to change { issuable.label_ids.size }.from(0).to(3)
          end
        end
      end
    end
  end
end
