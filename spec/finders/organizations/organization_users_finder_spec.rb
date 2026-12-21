# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Organizations::OrganizationUsersFinder, feature_category: :organization do
  let_it_be_with_reload(:organization) { create(:organization) }
  let_it_be(:organization_owner) { create(:organization_owner, organization: organization) }
  let_it_be(:organization_user) { create(:organization_user, organization: organization) }
  let_it_be(:other_organization_user) { create(:organization_user) }

  let(:current_user) { organization_owner.user }
  let(:search) { nil }
  let(:finder) { described_class.new(organization: organization, current_user: current_user, search: search) }

  subject(:result) { finder.execute.to_a }

  describe '#execute' do
    context 'when user is not authorized to read the organization users' do
      let(:current_user) { other_organization_user.user }

      it { is_expected.to be_empty }
    end

    context 'when user is a member but not an owner' do
      let(:current_user) { organization_user.user }

      it { is_expected.to contain_exactly(organization_owner, organization_user) }
    end

    context 'when the organization has blocked or banned users' do
      let_it_be(:blocked_organization_user) do
        create(:organization_user, organization: organization, user: create(:user, :blocked))
      end

      let_it_be(:banned_organization_user) do
        create(:organization_user, organization: organization, user: create(:user, :banned))
      end

      it 'returns them to an owner' do
        expect(result).to include(blocked_organization_user, banned_organization_user)
      end

      context 'when user is a member but not an owner' do
        let(:current_user) { organization_user.user }

        it { is_expected.to contain_exactly(organization_owner, organization_user) }
      end

      context 'when the search matches a blocked user' do
        let_it_be(:searched_blocked_organization_user) do
          create(:organization_user, organization: organization, user: create(:user, :blocked, name: 'Jane Searchable'))
        end

        let(:search) { 'searchable' }

        it 'returns them to an owner' do
          expect(result).to contain_exactly(searched_blocked_organization_user)
        end

        context 'when user is a member but not an owner' do
          let(:current_user) { organization_user.user }

          it { is_expected.to be_empty }
        end

        context 'when the term is dense' do
          let_it_be(:searched_active_organization_user) do
            create(:organization_user, organization: organization, user: create(:user, name: 'John Searchable'))
          end

          before do
            stub_const("#{described_class}::SPARSE_SEARCH_LIMIT", 1)
          end

          it 'returns them to an owner' do
            expect(result).to contain_exactly(searched_blocked_organization_user, searched_active_organization_user)
          end

          context 'when user is a member but not an owner' do
            let(:current_user) { organization_user.user }

            it { is_expected.to contain_exactly(searched_active_organization_user) }
          end
        end
      end
    end

    context 'when organization is nil' do
      let(:organization) { nil }

      it { is_expected.to be_empty }

      it 'returns an empty organization users relation' do
        expect(finder.execute.model).to eq(Organizations::OrganizationUser)
      end
    end

    context 'when user is authorized to read the organization users' do
      it 'returns all organization users' do
        expect(result).to contain_exactly(organization_owner, organization_user)
      end

      context 'when searching' do
        let_it_be(:searched_user) { create(:user, organizations: [], name: 'Jane Searchable', username: 'jsearch') }
        let_it_be(:searched_organization_user) do
          create(:organization_user, organization: organization, user: searched_user)
        end

        let_it_be(:outside_user) { create(:user, organizations: [], name: 'Jane Searchable', username: 'jsearch2') }
        let_it_be(:outside_organization_user) { create(:organization_user, user: outside_user) }

        context 'when search matches the name' do
          let(:search) { 'searchable' }

          it 'returns only matching organization users of the organization' do
            expect(result).to contain_exactly(searched_organization_user)
          end

          context 'when user is a member but not an owner' do
            let(:current_user) { organization_user.user }

            it { is_expected.to contain_exactly(searched_organization_user) }
          end
        end

        context 'when several organization users match' do
          let_it_be(:older_user) { create(:user, organizations: [], name: 'Ann Ordered') }
          let_it_be(:newer_user) { create(:user, organizations: [], name: 'Bob Ordered') }
          # Memberships in the opposite order to the users, so user_id and id orders differ.
          let_it_be(:newer_user_membership) do
            create(:organization_user, organization: organization, user: newer_user)
          end

          let_it_be(:older_user_membership) do
            create(:organization_user, organization: organization, user: older_user)
          end

          let(:search) { 'ordered' }

          it 'orders them by user id, newest first' do
            expect(result).to eq([newer_user_membership, older_user_membership])
          end

          it 'pages a dense term on users.id, so the cursor is an index condition on users_pkey', :aggregate_failures do
            stub_const("#{described_class}::SPARSE_SEARCH_LIMIT", 2)
            relation = finder.execute
            order = Gitlab::Pagination::Keyset::Order.extract_keyset_order_object(relation)
            next_page = order.apply_cursor_conditions(relation, { 'user_id' => newer_user.id })

            expect(next_page.to_sql).to include(%("users"."id" < #{newer_user.id}))
            expect(next_page).to eq([older_user_membership])
          end
        end

        context 'when choosing the plan from the match density' do
          let_it_be(:dense_organization_users) do
            create_list(:user, 2, organizations: [], name: 'Dense Density').map do |user|
              create(:organization_user, organization: organization, user: user)
            end
          end

          let(:search) { 'density' }
          let(:relation) { finder.execute }

          shared_examples 'pages newest first' do
            it 'returns the matching members newest first, and the next page after the cursor', :aggregate_failures do
              newest, oldest = dense_organization_users.reverse
              order = Gitlab::Pagination::Keyset::Order.extract_keyset_order_object(relation)
              next_page = order.apply_cursor_conditions(relation, { 'user_id' => newest.user_id })

              expect(relation.to_a).to eq([newest, oldest])
              expect(next_page.to_a).to eq([oldest])
            end
          end

          context 'when fewer members match than the sparse search limit' do
            before do
              stub_const("#{described_class}::SPARSE_SEARCH_LIMIT", 3)
            end

            it_behaves_like 'pages newest first'

            it 'sorts the matches from an unordered subquery' do
              expect(relation.to_sql).to match(
                /FROM \(SELECT .* LIMIT 3\) "?organization_users"? .* ORDER BY "organization_users"."user_id" DESC/
              )
            end
          end

          context 'when as many members match as the sparse search limit' do
            before do
              stub_const("#{described_class}::SPARSE_SEARCH_LIMIT", 2)
            end

            it_behaves_like 'pages newest first'

            it 'walks users by id' do
              expect(relation.to_sql).to end_with('ORDER BY "users"."id" DESC')
            end
          end

          context 'when the probe times out' do
            before do
              allow(ApplicationRecord).to receive(:with_fast_read_statement_timeout).and_raise(ActiveRecord::QueryCanceled)
              allow(Gitlab::ErrorTracking).to receive(:log_exception)
            end

            it_behaves_like 'pages newest first'

            it 'walks users by id and logs the timeout', :aggregate_failures do
              expect(relation.to_sql).to end_with('ORDER BY "users"."id" DESC')
              expect(Gitlab::ErrorTracking).to have_received(:log_exception)
                .with(an_instance_of(ActiveRecord::QueryCanceled))
            end
          end

          it 'pages the dense plan from a cursor that the sparse plan returned' do
            newest, oldest = dense_organization_users.reverse
            stub_const("#{described_class}::SPARSE_SEARCH_LIMIT", 3)
            sparse = finder.execute
            cursor = Gitlab::Pagination::Keyset::Order.extract_keyset_order_object(sparse).cursor_attributes_for_node(newest)

            stub_const("#{described_class}::SPARSE_SEARCH_LIMIT", 2)
            dense = finder.execute
            next_page = Gitlab::Pagination::Keyset::Order.extract_keyset_order_object(dense)
              .apply_cursor_conditions(dense, cursor)

            expect(next_page.to_a).to eq([oldest])
          end
        end

        context 'when no member matches' do
          let(:search) { 'nobodymatches' }

          it { is_expected.to be_empty }
        end

        context 'when search matches the username' do
          let(:search) { 'jsea' }

          it { is_expected.to contain_exactly(searched_organization_user) }
        end

        context 'when search is too short for partial matching' do
          let(:search) { 'js' }

          it { is_expected.to be_empty }
        end

        context 'when search is an empty string' do
          let(:search) { '' }

          it 'returns all organization users' do
            expect(result).to contain_exactly(organization_owner, organization_user, searched_organization_user)
          end
        end
      end
    end
  end
end
