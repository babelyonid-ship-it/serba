# frozen_string_literal: true

module JiraConnect
  # Gives the Forge admin page a link that opens the configuration page
  # outside the Jira iframe.
  class SessionsController < JiraConnect::ApplicationController
    accept_forge_invocation_token :create

    def create
      return render_403 if forge_invocation_token&.principal.blank?
      # A native Forge installation has no shared secret to sign the page token.
      return head :unprocessable_entity if current_jira_installation.forge?
      # A proxied installation signs in on its own instance, not on this one.
      return head :unprocessable_entity if current_jira_installation.proxy?

      render json: {
        subscriptions_url: jira_connect_subscriptions_url(jwt: page_token),
        expires_in: Integrations::JiraConnect::SessionToken::EXPIRES_IN.to_i
      }
    end

    private

    def page_token
      Integrations::JiraConnect::SessionToken
        .new(current_jira_installation, forge_invocation_token.principal)
        .for_url(jira_connect_subscriptions_url, jira_connect_base_url)
    end
  end
end
