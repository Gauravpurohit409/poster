require "rails_helper"

RSpec.describe "Project isolation", type: :request do
  include Devise::Test::IntegrationHelpers

  def second_project_for(owner, name: "Second desk")
    project = Project.create!(name: name)
    owner.memberships.create!(project: project, role: "owner")
    project.ensure_defaults!
    project
  end

  def inbound_payload(phone_number_id:, message_id:, from:, body:)
    {
      "value" => {
        "metadata" => { "phone_number_id" => phone_number_id },
        "messages" => [ { "id" => message_id, "from" => from, "timestamp" => Time.current.to_i.to_s, "type" => "text", "text" => { "body" => body } } ]
      }
    }
  end

  it "keeps one owner's two projects separate for data, consent, templates, and inbound webhooks" do
    owner = create(:user)
    first = owner.primary_project
    second = second_project_for(owner)
    first.whatsapp_account.update!(phone_number_id: "phone-a", waba_id: "waba-a")
    second.whatsapp_account.update!(phone_number_id: "phone-b", waba_id: "waba-b")

    first.tags.create!(name: "vip")
    second.tags.create!(name: "vip")
    first.contact_lists.create!(name: "Weekend")
    second.contact_lists.create!(name: "Weekend")
    first.contact_attribute_definitions.create!(key: "city", label: "City A", position: 0)
    second.contact_attribute_definitions.create!(key: "city", label: "City B", position: 0)
    first.contacts.create!(phone_number: "919830001111", name: "Asha A")
    second.contacts.create!(phone_number: "919830001111", name: "Asha B")
    Consent.record!(project: first, phone_number: "919830001111", source: "manual_entry", wording: "Desk A")
    Consent.record!(project: second, phone_number: "919830001111", source: "manual_entry", wording: "Desk B")
    template_a = create(:template, user: owner, project: first, status: "pending", name: "order_ready", meta_template_id: "tpl_shared")
    template_b = create(:template, user: owner, project: second, status: "pending", name: "order_ready", meta_template_id: "tpl_shared")
    OptSetting.ensure_for!(first).update!(opt_out_keywords: OptSetting::BUILTIN_OPT_OUT + [ "leave a" ])
    OptSetting.ensure_for!(second).update!(opt_out_keywords: OptSetting::BUILTIN_OPT_OUT + [ "leave b" ])

    expect { Consent.revoke!(user: owner, phone_number: "919830001111", reason: "stop") }.to raise_error(ArgumentError, /project is required/)
    expect { owner.contacts.create!(phone_number: "919830009999", name: "Loose") }.to raise_error(ArgumentError, /project is required/)

    Inbox::ApplyInboundMessages.call(inbound_payload(phone_number_id: "phone-a", message_id: "wamid.a", from: "919830001111", body: "leave a"))
    Templates::ApplyStatus.call("waba_id" => "waba-a", "value" => { "event" => "APPROVED", "message_template_id" => "tpl_shared", "message_template_name" => "order_ready" })

    expect(Consent.find_by(project: first, phone_number: "919830001111").revoked_at).to be_present
    expect(Consent.find_by(project: second, phone_number: "919830001111").revoked_at).to be_nil
    expect(template_a.reload.status).to eq("approved")
    expect(template_b.reload.status).to eq("pending")
    expect(first.inbound_messages.count).to eq(1)
    expect(second.inbound_messages.count).to eq(0)

    sign_in owner
    post switch_project_path(first)
    get contacts_path
    expect(response.body).to include("Asha A")
    expect(response.body).not_to include("Asha B")
    expect(response.body).to include("City A")
    expect(response.body).not_to include("City B")

    get templates_path
    expect(response.body).to include("order_ready")

    post switch_project_path(second)
    get contacts_path
    expect(response.body).to include("Asha B")
    expect(response.body).not_to include("Asha A")
    expect(response.body).to include("City B")
    expect(response.body).not_to include("City A")

    get manage_path
    expect(response.body).to include("leave b")
    expect(response.body).not_to include("leave a")
    expect(response.body).to include("Weekend")
    expect(response.body).to include("vip")
  end

  it "keeps campaign KPIs on the current project when one owner has two projects" do
    owner = create(:user)
    first = owner.primary_project
    second = second_project_for(owner)
    template_a = create(:template, user: owner, project: first, status: "approved")
    template_b = create(:template, user: owner, project: second, status: "approved")
    first.campaigns.create!(name: "First send", template: template_a, status: "completed", sent_count: 4, delivered_count: 4, read_count: 2, created_at: 1.day.ago)
    second.campaigns.create!(name: "Second send", template: template_b, status: "completed", sent_count: 10, delivered_count: 8, read_count: 1, created_at: 1.day.ago)
    InboundMessage.create!(whatsapp_account: first.whatsapp_account, wa_message_id: "kpi-a", from_number: "919830001111", body: "A", received_at: 1.hour.ago)
    InboundMessage.create!(whatsapp_account: second.whatsapp_account, wa_message_id: "kpi-b", from_number: "919830002222", body: "B", received_at: 1.hour.ago)

    kpi = Campaigns::ListQuery.new(owner, {}, project: second).call.kpi

    expect(kpi[:sent]).to eq(10)
    expect(kpi[:delivered]).to eq(8)
    expect(kpi[:read]).to eq(1)
    expect(kpi[:replied]).to eq(1)
  end

  it "keeps project data when the original owner is removed or deletes their login" do
    original = create(:user)
    successor = create(:user)
    project = original.primary_project
    project.memberships.create!(user: successor, role: "owner")
    contact = project.contacts.create!(phone_number: "919830001111", name: "Kept")
    template = create(:template, user: original, project: project, status: "approved")
    campaign = project.campaigns.create!(name: "Pickup", template: template, status: "draft")
    Consent.record!(project: project, phone_number: contact.phone_number, source: "manual_entry", wording: "Desk")
    original.primary_project.outbound_messages.create!(
      whatsapp_account: project.whatsapp_account,
      user: original,
      to_number: contact.phone_number,
      body: "Hello",
      kind: "chat",
      status: "sent",
      sent_at: Time.current
    )

    sign_in successor
    post switch_project_path(project)
    delete manage_member_path(project.memberships.find_by!(user: original))

    expect(response).to redirect_to(manage_path(anchor: "team"))
    expect(project.memberships.find_by(user: original)).to be_nil
    expect(contact.reload.user_id).to eq(successor.id)
    expect(template.reload.user_id).to eq(successor.id)
    expect(campaign.reload.user_id).to eq(successor.id)
    expect(project.whatsapp_account.reload.user_id).to eq(successor.id)
    expect(project.contacts.find_by(phone_number: contact.phone_number)).to be_present

    sign_in original
    delete user_registration_path

    expect(response).to redirect_to(root_path)
    expect(User.find_by(id: original.id)).to be_nil
    expect(Project.find_by(id: project.id)).to be_present
    expect(Contact.find_by(id: contact.id)).to be_present
    expect(Template.find_by(id: template.id)).to be_present
    expect(Campaign.find_by(id: campaign.id)).to be_present
    expect(Consent.find_by(project: project, phone_number: contact.phone_number)).to be_present
  end

  it "lets an invitee who already has a project join without mixing the two desks" do
    host = create(:user)
    invitee = create(:user)
    host_project = host.primary_project
    own_project = invitee.primary_project
    host_project.contacts.create!(phone_number: "919830001111", name: "Host contact")
    own_project.contacts.create!(phone_number: "919830002222", name: "Own contact")
    invite = host_project.invites.create!(email: invitee.email, role: "agent", invited_by: host)

    sign_in invitee
    post invite_path(invite.token)

    expect(response).to redirect_to(inbox_path)
    expect(invitee.memberships.find_by(project: host_project).role).to eq("agent")
    expect(invitee.memberships.find_by(project: own_project).role).to eq("owner")

    get contacts_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Host contact")
    expect(response.body).not_to include("Own contact")

    post switch_project_path(own_project)
    get contacts_path
    expect(response.body).to include("Own contact")
    expect(response.body).not_to include("Host contact")

    get dashboard_path
    expect(response).to have_http_status(:ok)
  end
end
