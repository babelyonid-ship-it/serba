# frozen_string_literal: true

require 'spec_helper'

RSpec.describe Ai::CatalogItemAbuseReportMailer, feature_category: :ai_catalog_curation do
  include EmailSpec::Matchers

  let_it_be(:reporter) { build_stubbed(:user, username: 'reporter_user') }
  let_it_be(:catalog_item) { build_stubbed(:ai_catalog_agent, name: 'Test Agent') }

  before do
    stub_application_setting(abuse_notification_email: 'admin@example.com')
    allow(User).to receive(:find_by_id).with(reporter.id).and_return(reporter)
    allow(Ai::Catalog::Item).to receive(:find_by_id).with(catalog_item.id).and_return(catalog_item)
  end

  describe '#notify' do
    let(:args) do
      {
        item_id: catalog_item.id,
        reason: 'Inappropriate content',
        message: 'This item contains offensive material'
      }
    end

    subject(:email) { described_class.notify(reporter.id, args) }

    context 'when all required parameters are present' do
      it { is_expected.to deliver_to 'admin@example.com' }
      it { is_expected.to have_subject "ATTENTION: #{catalog_item.name} flagged" }
      it { is_expected.to have_body_text 'Hello Admin' }
      it { is_expected.to have_body_text reporter.username }
      it { is_expected.to have_body_text catalog_item.name }
      it { is_expected.to have_body_text "(ID: #{catalog_item.id})" }
      it { is_expected.to have_body_text 'Inappropriate content' }
      it { is_expected.to have_body_text 'This item contains offensive material' }
      it { is_expected.to have_body_text 'aiCatalogAgentDelete' }

      it 'includes link to reporter' do
        expect(email.body.encoded).to include(Gitlab::Routing.url_helpers.user_url(reporter))
      end

      it 'includes link to catalog item' do
        catalog_item_url = Gitlab::UrlBuilder.build(catalog_item)
        expect(email.body.encoded).to include(catalog_item_url)
      end

      it 'includes catalog item URL in the correct format' do
        expected_url = "#{Settings.gitlab['url']}/explore/ai-catalog/agents/#{catalog_item.id}"
        expect(email.body.encoded).to include(expected_url)
      end

      it 'includes UI deletion instructions' do
        expect(email.body.encoded).to include('To delete the item from the UI:')
      end
    end

    context 'when message is not provided' do
      let(:args) do
        {
          item_id: catalog_item.id,
          reason: 'Spam'
        }
      end

      it { is_expected.to have_body_text 'Spam' }
      it { is_expected.not_to have_body_text 'This item contains offensive material' }
    end

    describe 'item types' do
      item_types = {
        agent: { mutation: 'aiCatalogAgentDelete', url_segment: 'agents' },
        flow: { mutation: 'aiCatalogFlowDelete', url_segment: 'flows' },
        third_party_flow: { mutation: 'aiCatalogThirdPartyFlowDelete', url_segment: 'agents' },
        skill: { mutation: nil, url_segment: 'skills' },
        software_factory: { mutation: nil, url_segment: nil }
      }

      it 'covers every storable item type' do
        expect(item_types.keys.map(&:to_s))
          .to match_array(Ai::Catalog::Item.item_types.keys - ['foundational_agent'])
      end

      it 'has an item URL for every type with a delete mutation' do
        items = described_class::MUTATION_NAMES.keys.map { |type| build_stubbed(:ai_catalog_item, type) }

        expect(items).to all(satisfy { |item| Gitlab::UrlBuilder.build(item).present? })
      end

      item_types.each do |item_type, expected|
        context "when item is a #{item_type}" do
          let(:item) { build_stubbed(:ai_catalog_item, item_type) }
          let(:args) { { item_id: item.id, reason: 'Inappropriate content' } }
          let(:body) { email.body.encoded }
          let(:html_body) { email.html_part.body.encoded }
          let(:text_body) { email.text_part.body.encoded }

          before do
            allow(Ai::Catalog::Item).to receive(:find_by_id).with(item.id).and_return(item)
          end

          it 'renders both parts', :aggregate_failures do
            expect(email).to deliver_to('admin@example.com')
            expect(email).to have_subject("ATTENTION: #{item.name} flagged")
            expect(html_body).to include("(ID: #{item.id})")
            expect(text_body).to include("(ID: #{item.id})")
          end

          if expected[:url_segment]
            it 'includes the item URL in both parts', :aggregate_failures do
              url = "#{Settings.gitlab['url']}/explore/ai-catalog/#{expected[:url_segment]}/#{item.id}"

              expect(html_body).to include(url)
              expect(text_body).to include(url)
            end
          else
            it 'leaves out the item link' do
              expect(body).not_to include('/explore/ai-catalog/')
            end
          end

          if expected[:mutation]
            it 'includes the delete instructions', :aggregate_failures do
              expect(body).to include('To delete the item from the UI:', expected[:mutation])
              expect(body).not_to include('published from the repository of the project')
            end
          else
            it 'includes the repository note instead of delete instructions', :aggregate_failures do
              expect(body).to include(
                'published from the repository of the project',
                Gitlab::UrlBuilder.build(item.project)
              )
              expect(body).not_to include('To delete the item from the UI:', 'mutation ai_catalog_item_delete')
            end
          end
        end
      end
    end

    context 'when user_id is missing' do
      before do
        allow(User).to receive(:find_by_id).with(nil).and_return(nil)
      end

      it 'does not send email' do
        expect { described_class.notify(nil, args).deliver_now }
          .not_to change { ActionMailer::Base.deliveries.count }
      end
    end

    context 'when item_id is missing' do
      let(:args) { { reason: 'Spam' } }

      before do
        allow(Ai::Catalog::Item).to receive(:find_by_id).with(nil).and_return(nil)
      end

      it 'does not send email' do
        expect { described_class.notify(reporter.id, args).deliver_now }
          .not_to change { ActionMailer::Base.deliveries.count }
      end
    end

    context 'when reason is missing' do
      let(:args) { { item_id: catalog_item.id } }

      it 'does not send email' do
        expect { described_class.notify(reporter.id, args).deliver_now }
          .not_to change { ActionMailer::Base.deliveries.count }
      end
    end

    context 'when abuse_notification_email is not set' do
      before do
        stub_application_setting(abuse_notification_email: nil)
      end

      it 'does not send email' do
        expect { described_class.notify(reporter.id, args).deliver_now }
          .not_to change { ActionMailer::Base.deliveries.count }
      end
    end
  end
end
