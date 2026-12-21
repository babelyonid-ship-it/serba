# frozen_string_literal: true

require 'spec_helper'

RSpec.describe 'Edit group settings', feature_category: :groups_and_projects do
  let_it_be(:user) { create(:user) }
  let_it_be(:developer) { create(:user) }
  let_it_be_with_refind(:group) { create(:group, name: 'Foo bar', path: 'foo', owners: user, developers: developer) }

  before do
    allow_next_instance_of(::Gitlab::Llm::DuoChat) do |instance|
      allow(instance).to receive_messages(credits_available?: true, usage_billing_forbidden?: false)
    end
    sign_in(user)
  end

  describe 'seat control settings', :js do
    let(:user_cap_available) { true }

    before do
      allow_next_found_instance_of(Group) do |instance|
        allow(instance).to receive(:user_cap_available?).and_return user_cap_available
      end
    end

    context 'when user cap feature is unavailable' do
      let(:user_cap_available) { false }

      before do
        visit edit_group_path(group)
      end

      it 'is not visible' do
        expect(page).to have_no_text('Seat control')
        expect(page).to have_no_text('Restricted access')
        expect(page).to have_no_text('Set user cap')
      end
    end

    context 'when user cap feature is available', :saas do
      let(:user_caps_selector) { '[name="group[new_user_signups_cap]"]' }

      context 'with no subscription' do
        before do
          visit edit_group_path(group)
        end

        it 'shows seat control without restricted access', :aggregate_failures do
          expect(page).to have_text('Seat control')
          expect(page).to have_text('Set user cap')
          expect(page).to have_no_text('Restricted access')
        end
      end

      context 'with a subscription' do
        let!(:subscription) { create(:gitlab_subscription, :ultimate, namespace: group) }

        before do
          allow(Gitlab::CurrentSettings.current_application_settings)
            .to receive(:should_check_namespace_plan?).and_return(true)
        end

        context 'when group is not the root group' do
          let(:subgroup) { create(:group, parent: group) }

          before do
            visit edit_group_path(subgroup)
          end

          it 'is not visible' do
            expect(page).to have_no_text('Seat control')
            expect(page).to have_no_text('Restricted access')
            expect(page).to have_no_text('Set user cap')
          end
        end

        context 'when the group is the root group' do
          before do
            visit edit_group_path(group)
          end

          it 'is visible and disables the user cap input field when open access is selected', :aggregate_failures do
            expect(page).to have_text('Seat control')
            expect(page).to have_text('Set user cap')
            expect(page).to have_text('Restricted access')
            expect(find('#group_new_user_signups_cap')).to be_disabled
          end

          it 'saves positive numbers for the user cap' do
            find_by_testid("seat-control-user-cap-radio").click

            find(user_caps_selector).set(5)
            within_testid("permissions-settings") do
              click_button 'Save changes'
            end

            expect(page).to have_text("Group 'Foo bar' was successfully updated.")
          end

          it 'does not allow a negative number for the user cap' do
            find_by_testid("seat-control-user-cap-radio").click

            find(user_caps_selector).set(-5)

            within_testid("permissions-settings") do
              click_button 'Save changes'
            end
            expect(page).to have_text('This field is required.')

            expect(page).to have_no_text("Group 'Foo bar' was successfully updated.")
          end

          it 'requires a number' do
            find_by_testid("seat-control-user-cap-radio").click

            expect(find(user_caps_selector).value).to eq("")

            within_testid("permissions-settings") do
              click_button 'Save changes'
            end
            expect(page).to have_text('This field is required.')

            expect(page).to have_no_text("Group 'Foo bar' was successfully updated.")
          end

          it 'hides the required error when the user selects open access' do
            find_by_testid("seat-control-user-cap-radio").click

            expect(find(user_caps_selector).value).to eq("")

            within_testid("permissions-settings") do
              click_button 'Save changes'
            end
            expect(page).to have_text('This field is required.')
            expect(page).to have_css("#{user_caps_selector}.gl-field-error-outline")

            find_by_testid("seat-control-off-radio").click

            expect(page).to have_no_text('This field is required.')
            expect(page).to have_no_css("#{user_caps_selector}.gl-field-error-outline")
          end

          it 'saves restricted access' do
            choose 'Restricted access'

            within_testid('permissions-settings') do
              click_button 'Save changes'
            end

            expect(page).to have_text("Group 'Foo bar' was successfully updated.")
            expect(page).to have_checked_field 'Restricted access'
          end

          context 'when the group cannot set a user cap or block seat overages' do
            before do
              create(:group_group_link, shared_group: group)
              visit edit_group_path(group)
            end

            it 'disables both options' do
              expect(find('#group_seat_control_block_overages')).to be_disabled
              expect(find('#group_seat_control_user_cap')).to be_disabled
              expect(find(user_caps_selector)).to be_disabled
              expect(page).to have_text 'Restricted access and user cap cannot be turned on. ' \
                'The group or one of its subgroups or projects is shared externally.'
            end
          end

          describe 'BSO warning message' do
            let(:saml_scim_warning_text) do
              'SAML/SCIM provisioning is active. ' \
                'With restricted access turned on and if no seats are available, new users provisioned through ' \
                'SAML/SCIM are assigned the non-billable Minimal Access role.'
            end

            context 'when SAML/SCIM provisioning is configured' do
              let_it_be(:saml_provider) { create(:saml_provider, group: group) }

              it 'displays the warning' do
                saml_help_path = help_page_path('user/group/saml_sso/_index.md')
                scim_help_path = help_page_path('user/group/saml_sso/scim_setup.md')

                within('#js-seat-control') do
                  expect(page).to have_link('SAML', href: saml_help_path)
                  expect(page).to have_link('SCIM', href: scim_help_path)
                  expect(page).to have_text(saml_scim_warning_text)
                end
              end
            end

            context 'when SAML/SCIM provisioning is not configured' do
              it 'does not display the warning' do
                expect(page).to have_no_text(saml_scim_warning_text)
              end
            end
          end

          context 'when contract overages are not allowed' do
            let!(:subscription) do
              create(:gitlab_subscription, :ultimate, namespace: group, contract_overages_allowed: false)
            end

            it 'explains restricted access force enablement and hides seat control options', :aggregate_failures do
              expect(page).to have_text('Restricted access is turned on for your subscription by default.')
              expect(page).to have_text(
                'This setting prevents overages when no seats are available. Purchase more seats to add users.'
              )

              expect(page).to have_no_text('Invitations above seat count are blocked')
              expect(page).to have_no_text('Set user cap')
              expect(page).to have_no_text(
                'Users who are added or request access beyond the user cap must be approved by a group owner.'
              )
              expect(page).to have_no_text('Open access')
              expect(page).to have_no_text('Invitations do not need to be approved by a group owner.')
            end
          end
        end
      end
    end

    describe 'form submit button' do
      def fill_in_new_user_signups_cap(new_user_signups_cap_value)
        page.within('#js-permissions-settings') do
          fill_in 'group[new_user_signups_cap]', with: new_user_signups_cap_value
          click_button 'Save changes'
        end
      end

      shared_examples 'successful form submit' do
        it 'shows form submit successful message' do
          fill_in_new_user_signups_cap(new_user_signups_cap_value)

          expect(page).to have_text("Group 'Foo bar' was successfully updated.")
        end
      end

      before do
        group.namespace_settings.update!(seat_control: :user_cap, new_user_signups_cap: group.group_members.count)
      end

      context 'when changing seat control setting from user cap to off' do
        before do
          group.namespace_settings.update!(seat_control: :user_cap, new_user_signups_cap: 5)
          visit edit_group_path(group, anchor: 'js-permissions-settings')
        end

        it 'shows a confirmation modal' do
          find_by_testid("seat-control-off-radio").click

          save_permissions_group

          expect(page).to have_css('#confirm-general-permissions-changes')
          expect(page).to have_css(
            '#confirm-general-permissions-changes .modal-body',
            text: 'By making this change, you will automatically approve all users who are pending approval.'
          )
        end

        it 'saves the new setting' do
          find_by_testid("seat-control-off-radio").click

          save_permissions_group

          click_button 'Approve users'

          expect(page).to have_checked_field("group_seat_control_off")
        end
      end

      context 'when the auto approve pending users feature flag is enabled' do
        before do
          stub_feature_flags(saas_user_caps_auto_approve_pending_users_on_cap_increase: true)
          visit edit_group_path(group, anchor: 'js-permissions-settings')
        end

        context 'when it should show confirmation modal' do
          context 'if user cap increases' do
            let(:new_user_signups_cap_value) { group.namespace_settings.new_user_signups_cap + 1 }

            it 'shows #confirm-general-permissions-changes modal' do
              fill_in_new_user_signups_cap(new_user_signups_cap_value)

              expect(page).to have_css('#confirm-general-permissions-changes')
              expect(page).to have_css(
                '#confirm-general-permissions-changes .modal-body',
                text: 'By making this change, you will automatically approve all users who are pending approval.'
              )
            end
          end
        end

        context 'when it should not show confirmation modal' do
          context 'if user cap decreases' do
            it_behaves_like 'successful form submit' do
              let(:new_user_signups_cap_value) { group.namespace_settings.new_user_signups_cap - 1 }
            end
          end

          context 'if user cap changes from unlimited to limited' do
            before do
              group.namespace_settings.update!(seat_control: :off, new_user_signups_cap: nil)
              visit edit_group_path(group, anchor: 'js-permissions-settings')
            end

            it 'shows form submit successful message' do
              find_by_testid("seat-control-user-cap-radio").click

              fill_in_new_user_signups_cap(1)

              expect(page).to have_text("Group 'Foo bar' was successfully updated.")
            end
          end
        end
      end

      context 'when the auto approve pending users feature flag is disabled' do
        before do
          stub_feature_flags(saas_user_caps_auto_approve_pending_users_on_cap_increase: false)
          visit edit_group_path(group, anchor: 'js-permissions-settings')
        end

        context 'when it should not show confirmation modal' do
          context 'if user cap increases' do
            it_behaves_like 'successful form submit' do
              let(:new_user_signups_cap_value) { group.namespace_settings.new_user_signups_cap + 1 }
            end
          end

          context 'if user cap decreases' do
            it_behaves_like 'successful form submit' do
              let(:new_user_signups_cap_value) { group.namespace_settings.new_user_signups_cap - 1 }
            end
          end

          context 'if user cap changes from unlimited to limited' do
            before do
              group.namespace_settings.update!(seat_control: :off, new_user_signups_cap: nil)
              visit edit_group_path(group, anchor: 'js-permissions-settings')
            end

            it 'shows form submit successful message' do
              find_by_testid("seat-control-user-cap-radio").click

              fill_in_new_user_signups_cap(1)

              expect(page).to have_text("Group 'Foo bar' was successfully updated.")
            end
          end
        end
      end
    end
  end

  describe 'prevent project sharing setting', :js, :saas do
    context 'when user cap is enabled' do
      before do
        group.namespace_settings.update!(seat_control: :user_cap, new_user_signups_cap: 10)
      end

      it 'forces prevent_sharing_groups_outside_hierarchy on and prevents it from being disabled' do
        visit edit_group_path(group, anchor: 'js-permissions-settings')

        expect(page).to have_checked_field('group_prevent_sharing_groups_outside_hierarchy')

        uncheck 'group_prevent_sharing_groups_outside_hierarchy'

        page.within('#js-permissions-settings') do
          click_button 'Save changes'
        end

        expect(page).to have_checked_field('group_prevent_sharing_groups_outside_hierarchy')
      end

      it 'does not force share_with_group_lock on and allows independent configuration' do
        visit edit_group_path(group, anchor: 'js-permissions-settings')

        expect(page).to have_unchecked_field('group_share_with_group_lock')

        check 'group_share_with_group_lock'

        page.within('#js-permissions-settings') do
          click_button 'Save changes'
        end

        expect(page).to have_checked_field('group_share_with_group_lock')

        uncheck 'group_share_with_group_lock'

        page.within('#js-permissions-settings') do
          click_button 'Save changes'
        end

        expect(page).to have_unchecked_field('group_share_with_group_lock')
      end
    end
  end

  def save_permissions_group
    within_testid('permissions-settings') do
      click_button 'Save changes'
    end
  end
end
