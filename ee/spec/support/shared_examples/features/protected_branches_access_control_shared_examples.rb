# frozen_string_literal: true

RSpec.shared_examples "protected branches > access control > EE" do
  include Spec::Support::Helpers::ModalHelpers

  let_it_be(:roles, freeze: false) { ProtectedRef::AccessLevel.human_access_levels.except(::Gitlab::Access::NO_ACCESS) }
  let_it_be(:edit_form, freeze: false) { '.js-protected-branch-edit-form' }

  %w[merge push].each do |git_operation|
    context "for operation: #{git_operation}" do
      # Need to set a default for the `git_operation` access level that _isn't_ being tested
      let(:other_git_operation) { git_operation == 'merge' ? 'push' : 'merge' }
      let(:user_to_allow) { create(:user) }
      let(:group_to_allow) { create(:group) }

      before do
        project.add_developer(user_to_allow)
        project.project_group_links.create!(group: group_to_allow, group_access: ::Gitlab::Access::DEVELOPER)
      end

      def create_protected_branch(git_operation:, other_git_operation:)
        visit project_protected_branches_path(project)

        show_add_form
        set_protected_branch_name('master')
        set_allowed_to(git_operation, roles.values)
        set_allowed_to(git_operation, group_to_allow.name)
        set_allowed_to(git_operation, user_to_allow.name)
        set_allowed_to(other_git_operation)

        click_on_protect

        expect(page).to have_css('.js-protected-branch-edit-form .ref-name', text: 'master')
      end

      def access_levels_for(git_operation)
        ProtectedBranch.last.public_send("#{git_operation}_access_levels")
      end

      # @note The edit form saves on the dropdown's `hidden` event with no UI feedback, so wait on the DB state.
      def wait_for_access_levels(description, git_operation)
        wait_for(description, polling_interval: 0.1) { yield access_levels_for(git_operation) }
      end

      it "allows creating protected branches that roles, users, and groups can #{git_operation} to" do
        create_protected_branch(git_operation: git_operation, other_git_operation: other_git_operation)

        expect(ProtectedBranch.count).to eq(1)
        access_levels = access_levels_for(git_operation)

        expect(access_levels.for_role.map(&:access_level)).to include(*roles.keys)
        expect(access_levels.filter_map(&:user_id)).to include(user_to_allow.id)
        expect(access_levels.filter_map(&:group_id)).to include(group_to_allow.id)
      end

      it "allows updating protected branches so that roles and users can #{git_operation} to it" do
        visit project_protected_branches_path(project)

        show_add_form
        set_protected_branch_name('master')
        # Not the default Maintainers: clicking every role in the edit form would toggle a preselected one off.
        set_allowed_to(git_operation, 'No one')
        set_allowed_to(other_git_operation)

        click_on_protect

        expect(page).to have_css('.js-protected-branch-edit-form .ref-name', text: 'master')

        set_allowed_to(git_operation, roles.values, form: edit_form)
        wait_for_access_levels('roles saved', git_operation) do |levels|
          (roles.keys - levels.for_role.map(&:access_level)).empty?
        end

        set_allowed_to(git_operation, group_to_allow.name, form: edit_form)
        wait_for_access_levels('group saved', git_operation) do |levels|
          levels.map(&:group_id).include?(group_to_allow.id)
        end

        set_allowed_to(git_operation, user_to_allow.name, form: edit_form)
        wait_for_access_levels('user saved', git_operation) do |levels|
          levels.map(&:user_id).include?(user_to_allow.id)
        end

        expect(ProtectedBranch.count).to eq(1)
        access_levels = access_levels_for(git_operation)

        expect(access_levels.for_role.map(&:access_level)).to include(*roles.keys)
        expect(access_levels.filter_map(&:user_id)).to include(user_to_allow.id)
        expect(access_levels.filter_map(&:group_id)).to include(group_to_allow.id)
      end

      it "allows updating protected branches so that roles and users cannot #{git_operation} to it" do
        create_protected_branch(git_operation: git_operation, other_git_operation: other_git_operation)

        set_allowed_to(git_operation, roles.values, form: edit_form)
        wait_for_access_levels('roles removed', git_operation) { |levels| levels.for_role.empty? }

        set_allowed_to(git_operation, group_to_allow.name, form: edit_form)
        wait_for_access_levels('group removed', git_operation) do |levels|
          levels.map(&:group_id).exclude?(group_to_allow.id)
        end

        set_allowed_to(git_operation, user_to_allow.name, form: edit_form)
        wait_for_access_levels('user removed', git_operation) do |levels|
          levels.map(&:user_id).exclude?(user_to_allow.id)
        end

        expect(ProtectedBranch.count).to eq(1)
        expect(access_levels_for(git_operation)).to be_empty
      end
    end
  end

  describe 'protected branch restrictions' do
    let!(:protected_branch) { create(:protected_branch, project: project) }

    before do
      stub_licensed_features(unprotection_restrictions: true)
    end

    it 'unprotect/delete can be performed by a maintainer' do
      visit project_protected_branches_path(project)

      expect(page).to have_testid('protected-branch')
      accept_gl_confirm(button_text: 'Unprotect branch') { click_on 'Unprotect' }
      expect(page).to have_no_testid('protected-branch')
    end
  end
end
