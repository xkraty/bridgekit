require "base64"

# The server side of the demo pages: it receives what the components send
# and shows it back, so each round trip can be seen on the phone.
class DemoController < ApplicationController
  # The last device tokens "push" posted, newest first, for the push page.
  # In memory: they go when the server restarts.
  TOKENS = Concurrent::Array.new

  # Any form: flashes what arrived and goes back to the page.
  def echo
    fields = params.except(:controller, :action, :authenticity_token, :commit, :return_to).to_unsafe_h
    redirect_back_or_to root_path, notice: "Received #{fields.to_query.presence || 'an empty form'}"
  end

  # The Tabs page's buttons: which menu the layout renders from now on.
  def menu
    cookies.permanent[:menu] = params[:name].presence_in(%w[main admin none]) || "main"
    redirect_to component_path("tabs")
  end

  PEOPLE = %w[Ana Bruno Carla Diego Elena Fabio Greta Hugo Irene Jorge Lucía Marta].product(%w[Costa Longo Pérez Ricci])
                                                                                  .map { |names| names.join(" ") }.freeze

  # autocomplete's options: the first ten with that name.
  def people
    found = PEOPLE.each_with_index.select { |name, _| name.downcase.include?(params[:q].to_s.strip.downcase) }
    options = found.first(10).map do |name, id|
      { value: id, title: name, subtitle: "Person #{id + 1}", initials: name.scan(/\b\p{Lu}/).join, color: %w[#5856d6 #34c759 #ff9500][id % 3] }
    end
    render json: { options:, note: ("Type a name to find the rest." if found.size > 10) }
  end

  # date-picker's marks: how full each day of a month is.
  def month
    first = Date.strptime(params[:month], "%Y-%m")
    render json: first.all_month.reject(&:sunday?).to_h { |day| [ day.iso8601, (day.jd * 7 % 11) / 10.0 ] }
  end

  # A booking saved from the pager's page: on to its day.
  def book
    redirect_to component_path("pager", day: params[:day], person: params[:person])
  end

  # document-scan's file input.
  def upload
    files = Array(params[:files]).compact_blank
    message = files.map { |file| "#{file.original_filename} (#{file.content_type}, #{file.size.to_fs(:human_size)})" }
    redirect_to component_path("document-scan"), notice: message.any? ? "Uploaded #{message.to_sentence}" : "No file arrived"
  end

  def sample_pdf
    send_data SamplePdf.render, type: "application/pdf", disposition: "inline", filename: "bridgekit-sample.pdf"
  end

  def sample_ics
    starts = 1.day.from_now.change(hour: 10)
    send_data <<~ICS.gsub("\n", "\r\n"), type: "text/calendar", disposition: "attachment", filename: "bridgekit-demo.ics"
      BEGIN:VCALENDAR
      VERSION:2.0
      PRODID:-//bridgekit//demo//EN
      BEGIN:VEVENT
      UID:bridgekit-demo-#{starts.to_i}@example.com
      DTSTAMP:#{Time.now.utc.strftime('%Y%m%dT%H%M%SZ')}
      DTSTART:#{starts.utc.strftime('%Y%m%dT%H%M%SZ')}
      DTEND:#{(starts + 1.hour).utc.strftime('%Y%m%dT%H%M%SZ')}
      SUMMARY:bridgekit demo
      LOCATION:Plaza Mayor\\, Madrid
      END:VEVENT
      END:VCALENDAR
    ICS
  end

  # sign-in's form. The demo only decodes the id token to show its claims;
  # a real app verifies its signature, issuer, audience, expiry and nonce
  # (see docs/components/sign-in.md).
  def sign_in
    claims = decode_jwt(params[:id_token].to_s)
    nonce_ok = claims["nonce"].present? && ActiveSupport::SecurityUtils.secure_compare(claims["nonce"].to_s, session[:sign_in_nonce].to_s)
    session[:signed_in] = {
      "provider" => params[:provider],
      "email" => claims["email"] || params[:email],
      "name" => [ params[:given_name], params[:family_name] ].compact_blank.join(" ").presence || claims["name"],
      "sub" => claims["sub"],
      "aud" => claims["aud"],
      "iss" => claims["iss"],
      "nonce_matches" => nonce_ok,
      "authorization_code" => params[:authorization_code].present?
    }
    redirect_to component_path("sign-in"), notice: "Signed in with #{params[:provider]}"
  rescue ArgumentError, JSON::ParserError
    redirect_to component_path("sign-in"), alert: "The id token couldn't be read"
  end

  def sign_out
    session.delete(:signed_in)
    redirect_to component_path("sign-in"), notice: "Signed out"
  end

  # push's POST: { notification_token: { token, platform, device, authorization } }.
  def notification_token
    attributes = params.require(:notification_token).permit(:token, :platform, :device, :authorization).to_h
    TOKENS.delete_if { |saved| saved["token"] == attributes["token"] && saved["platform"] == attributes["platform"] }
    TOKENS.unshift(attributes.merge("at" => Time.current.to_fs(:db)))
    TOKENS.pop while TOKENS.size > 10
    logger.info "push token: #{attributes.inspect}"
    head :created
  end

  private
    def decode_jwt(token)
      payload = token.split(".")[1] or raise ArgumentError, "not a JWT"
      JSON.parse(Base64.urlsafe_decode64(payload + "=" * (-payload.size % 4)))
    end
end
