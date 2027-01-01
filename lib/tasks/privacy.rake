namespace :privacy do
  desc "Delete one person (phone number or WhatsApp user id) from a desk, keeping an opt-out hash when they had opted out"
  task :erase_phone, [ :user_id, :phone ] => :environment do |_task, args|
    user = User.find(args[:user_id])
    value = args[:phone].to_s.strip
    # A business-scoped user id looks like "US.13491208655302741918".
    identity = value.match?(/\A[A-Z]{2}\./) ? { bsuid: value } : { phone_number: value }
    Privacy::ErasePhone.call(user: user, **identity)
    puts "Erased #{identity[:bsuid] || PhoneNumbers.normalize(value)} for user #{user.id}"
  end
end
