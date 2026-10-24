# Be sure to restart your server when you modify this file.

# Application-wide Content Security Policy, enforced in every environment.
# See the Securing Rails Applications Guide for more information:
# https://guides.rubyonrails.org/security.html#content-security-policy-header
#
# style-src allows inline styles because style="" attributes cannot carry a
# nonce; scripts still need the per-request nonce. form-action is left unset
# until the Stripe Checkout redirect (P6) can be listed with it.

Rails.application.configure do
  config.content_security_policy do |policy|
    policy.default_src     :self
    policy.script_src      :self
    policy.style_src       :self, :unsafe_inline
    policy.img_src         :self, :data
    policy.font_src        :self, :data
    policy.connect_src     :self
    policy.object_src      :none
    policy.base_uri        :self
    policy.frame_ancestors :none
  end

  # A fresh random nonce per request for importmap and inline scripts.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  config.content_security_policy_nonce_directives = %w[ script-src ]
end
