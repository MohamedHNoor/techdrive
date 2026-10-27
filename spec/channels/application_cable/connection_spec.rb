require "rails_helper"

RSpec.describe ApplicationCable::Connection, type: :channel do
  def connect_with(session)
    cookies.signed[:session_id] = session&.id
    connect
  end

  it "connects a valid staff session as that user" do
    session = create(:session, user: world.staff_sam)

    connect_with(session)

    expect(connection.current_user).to eq(world.staff_sam)
  end

  it "connects an administrator who has entered the code" do
    connect_with(create(:session, :mfa_verified, user: world.admin))

    expect(connection.current_user).to eq(world.admin)
  end

  it "rejects a connection without a cookie" do
    expect { connect }.to have_rejected_connection
  end

  it "rejects an unknown session" do
    cookies.signed[:session_id] = SecureRandom.uuid

    expect { connect }.to have_rejected_connection
  end

  it "rejects an expired session" do
    session = create(:session, user: world.staff_sam, last_active_at: 15.days.ago)

    expect { connect_with(session) }.to have_rejected_connection
  end

  it "rejects a deactivated user" do
    session = create(:session, user: world.staff_sam)
    world.staff_sam.update!(deactivated_at: Time.current)

    expect { connect_with(session) }.to have_rejected_connection
  end

  it "rejects an administrator still waiting to enter the code" do
    expect { connect_with(create(:session, user: world.admin)) }.to have_rejected_connection
  end

  it "rejects a tampered cookie" do
    cookies[:session_id] = create(:session, user: world.staff_sam).id

    expect { connect }.to have_rejected_connection
  end
end
