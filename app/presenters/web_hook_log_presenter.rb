# frozen_string_literal: true

class WebHookLogPresenter < Gitlab::View::Presenter::Delegated
  presents ::WebHookLog

  def details_path
    web_hook.present.logs_details_path(self)
  end

  def retry_path
    web_hook.present.logs_retry_path(self)
  end

  def resend_disabled_reason
    if oversize?
      _('Request data is too large')
    elsif !request_data_logged?
      _('Request data was not logged')
    end
  end
end
