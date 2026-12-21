# frozen_string_literal: true

require 'spec_helper'

RSpec.describe "Dashboard Issues Feed", feature_category: :planning_views do
  describe "GET /issues" do
    let!(:user) do
      user = create(:user, email: 'private1@example.com')
      public_email = create(:email, :confirmed, user: user, email: 'public1@example.com')
      user.update!(public_email: public_email.email)
      user
    end

    let!(:assignee) do
      user = create(:user, email: 'private2@example.com')
      public_email = create(:email, :confirmed, user: user, email: 'public2@example.com')
      user.update!(public_email: public_email.email)
      user
    end

    let!(:project1) { create(:project) }
    let!(:project2) { create(:project) }

    before do
      project1.add_maintainer(user)
      project2.add_maintainer(user)
    end

    describe "atom feed" do
      it "returns 400 if no filter is used" do
        personal_access_token = create(:personal_access_token, user: user)

        visit issues_dashboard_path(:atom, private_token: personal_access_token.token)

        expect(response_headers['Content-Type']).to have_text('application/atom+xml')
        expect(page.status_code).to eq(400)
      end

      it "renders atom feed via personal access token" do
        personal_access_token = create(:personal_access_token, user: user)

        visit issues_dashboard_path(:atom, private_token: personal_access_token.token, assignee_username: user.username)

        expect(response_headers['Content-Type']).to have_text('application/atom+xml')
        expect(body).to have_css('title', text: "#{user.name} issues")
      end

      it "renders atom feed via feed token" do
        visit issues_dashboard_path(:atom, feed_token: user.feed_token, assignee_username: user.username)

        expect(response_headers['Content-Type']).to have_text('application/atom+xml')
        expect(body).to have_css('title', text: "#{user.name} issues")
      end

      it "renders atom feed with url parameters" do
        visit issues_dashboard_path(:atom, feed_token: user.feed_token, state: 'opened', assignee_username: user.username)

        link = find('link[type="application/atom+xml"]')
        params = CGI.parse(URI.parse(link[:href]).query)

        expect(params).to include('feed_token' => [user.feed_token])
        expect(params).to include('state' => ['opened'])
        expect(params).to include('assignee_username' => [user.username.to_s])
      end

      context "with issue with basic fields" do
        let!(:issue2) { create(:issue, author: user, assignees: [assignee], project: project2, description: 'test desc') }

        it "renders issue fields" do
          visit issues_dashboard_path(:atom, feed_token: user.feed_token, assignee_username: assignee.username)

          entry = find(:xpath, "//feed/entry[contains(summary/text(),'#{issue2.title}')]")

          expect(entry).to be_present
          expect(entry).to have_css('author email', text: issue2.author_public_email)
          expect(entry).to have_css('assignees email', text: assignee.public_email)
          expect(entry).to have_no_css('labels')
          expect(entry).to have_no_css('milestone')
          expect(entry).to have_css('content', text: issue2.description)
        end
      end

      context "with issue with label and milestone" do
        let!(:milestone1) { create(:milestone, project: project1, title: 'v1') }
        let!(:label1)     { create(:label, project: project1, title: 'label1') }
        let!(:issue1)     { create(:issue, author: user, assignees: [assignee], project: project1, milestone: milestone1) }

        before do
          issue1.labels << label1
        end

        it "renders issue label and milestone info" do
          visit issues_dashboard_path(:atom, feed_token: user.feed_token, assignee_username: assignee.username)

          entry = find(:xpath, "//feed/entry[contains(summary/text(),'#{issue1.title}')]")

          expect(entry).to be_present
          expect(entry).to have_css('author email', text: issue1.author_public_email)
          expect(entry).to have_css('assignees email', text: assignee.public_email)
          expect(entry).to have_css('labels label', text: label1.title)
          expect(entry).to have_css('milestone', text: milestone1.title)
          expect(entry).to have_no_css('content')
        end
      end
    end
  end
end
