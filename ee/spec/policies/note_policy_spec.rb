# frozen_string_literal: true

require 'spec_helper'

RSpec.describe NotePolicy, feature_category: :team_planning do
  describe '#rules' do
    let_it_be(:non_member) { create(:user) }
    let_it_be(:author) { create(:user) }

    let_it_be_with_reload(:group) { create(:group) }
    let_it_be(:reporter) { create(:user, reporter_of: group) }
    let_it_be(:developer) { create(:user, developer_of: group) }
    let_it_be(:maintainer) { create(:user, maintainer_of: group) }
    let_it_be(:guest) { create(:user, guest_of: group) }
    let_it_be_with_reload(:epic) { create(:epic, group: group, author: author) }
    let_it_be_with_refind(:note) { create(:note, :on_epic, noteable: epic) }

    before do
      stub_licensed_features(epics: true)
    end

    def permissions(user)
      described_class.new(user, note)
    end

    shared_examples_for 'private notes' do
      context 'with non member' do
        subject { permissions(non_member) }

        it 'does not allow non members to read notes' do
          expect_disallowed(:read_note, :admin_note)
        end
      end

      context 'with reporter' do
        subject { permissions(reporter) }

        it 'allows reporter to read notes' do
          expect_allowed(:read_note)
          expect_disallowed(:admin_note)
        end
      end

      context 'with developer' do
        subject { permissions(developer) }

        it 'allows developer to read notes' do
          expect_allowed(:read_note)
          expect_disallowed(:admin_note)
        end
      end

      context 'with maintainer' do
        subject { permissions(maintainer) }

        it 'allows maintainers to read notes and admin them' do
          expect_allowed(:read_note, :admin_note)
        end
      end
    end

    context 'for epics in a public group' do
      context 'with non-confidential notes' do
        context 'with non member' do
          subject { permissions(non_member) }

          it 'allows non members to read notes' do
            expect_allowed(:read_note)
            expect_disallowed(:admin_note)
          end
        end

        context 'with guest' do
          subject { permissions(guest) }

          it 'allows guests only to read notes' do
            expect_allowed(:read_note)
            expect_disallowed(:admin_note)
          end
        end

        context 'with reporter' do
          subject { permissions(reporter) }

          it 'allows reporters only to read notes' do
            expect_allowed(:read_note)
            expect_disallowed(:admin_note)
          end
        end

        context 'with developer' do
          subject { permissions(developer) }

          it 'allows developers only to read notes' do
            expect_allowed(:read_note)
            expect_disallowed(:admin_note)
          end
        end

        context 'with maintainer' do
          subject { permissions(maintainer) }

          it 'allows maintainers to read notes and admin them' do
            expect_allowed(:read_note, :admin_note)
          end
        end

        context 'with author' do
          subject { permissions(author) }

          it 'allows noteable author to read notes' do
            expect_allowed(:read_note)
            expect_disallowed(:admin_note)
          end
        end
      end

      context 'with confidential notes' do
        let_it_be_with_refind(:note) { create(:note, :confidential, :on_epic, noteable: epic) }

        it_behaves_like 'private notes'

        context 'with guest' do
          subject { permissions(guest) }

          it 'does not allow guests to read confidential notes and replies' do
            expect_disallowed(:read_note, :admin_note)
          end
        end

        context 'with author' do
          subject { permissions(author) }

          it 'does not allow noteable author to read note' do
            expect_disallowed(:read_note, :admin_note)
          end
        end
      end
    end

    context 'for epics in a private group' do
      before do
        group.update!(visibility_level: Gitlab::VisibilityLevel::PRIVATE)
      end

      it_behaves_like 'private notes'

      context 'with guest' do
        subject { permissions(guest) }

        it 'does not allow guests to read notes' do
          expect_allowed(:read_note)
          expect_disallowed(:admin_note)
        end
      end
    end

    context 'for a group-level work item with a locked discussion' do
      let_it_be_with_reload(:work_item) { create(:work_item, :epic, namespace: group, discussion_locked: true) }
      let_it_be_with_refind(:note) { create(:note, noteable: work_item, namespace: group, project: nil) }

      context 'with developer' do
        subject { permissions(developer) }

        it 'allows group members to resolve notes' do
          expect_allowed(:resolve_note)
        end
      end

      context 'with guest' do
        subject { permissions(guest) }

        it 'does not allow guests who are not the author to resolve notes' do
          expect_disallowed(:resolve_note)
        end
      end

      context 'with non member' do
        subject { permissions(non_member) }

        it 'does not allow non members to resolve notes' do
          expect_disallowed(:resolve_note)
        end
      end
    end
  end

  describe 'internal notes for a workplan session token', :request_store do
    let_it_be(:project) { create(:project) }
    let_it_be(:developer) { create(:user, developer_of: project) }
    let_it_be(:issue) { create(:issue, project: project) }
    let_it_be(:internal_note) do
      create(:note, project: project, noteable: issue, author: developer, confidential: true)
    end

    let_it_be(:public_note) { create(:note, project: project, noteable: issue) }
    let_it_be(:workplan_workflow) do
      create(:duo_workflows_workflow, project: project, user: developer,
        workflow_definition: ::Ai::Catalog::FoundationalFlow.workplan_v1.reference)
    end

    before do
      ::Current.token_info = { token_scopes: [:ai_workflows, :"duo_workflow:#{workplan_workflow.id}"] }
    end

    context 'with an internal note' do
      subject { described_class.new(developer, internal_note) }

      it 'prevents every action on it' do
        expect_disallowed(:read_note, :admin_note, :update_note, :delete_note, :resolve_note, :reposition_note,
          :award_emoji)
      end
    end

    context 'with a public note' do
      subject { described_class.new(developer, public_note) }

      it { expect_allowed(:read_note) }
    end

    context 'without a workplan session token' do
      subject { described_class.new(developer, internal_note) }

      before do
        ::Current.token_info = { token_scopes: [:ai_workflows] }
      end

      it { expect_allowed(:read_note) }
    end
  end
end
