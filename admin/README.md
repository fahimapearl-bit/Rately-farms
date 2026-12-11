# Rately Farms — Admin Console

Flutter অ্যাপের ঠিক পাশে চলা স্ট্যাটিক অ্যাডমিন ড্যাশবোর্ড (কোনো বিল্ড স্টেপ নেই)।
একই Supabase প্রজেক্ট, একই টেবিল, একই প্যালেট (`lib/app_colors.dart`)।

## ফাইল
- `index.html` — শেল, লগইন, মোডাল, টোস্ট
- `styles.css` — `AppColors.light` / `AppColors.dark` ম্যাপ করা CSS ভেরিয়েবল
- `config.js` — Supabase URL/Key + ADMIN_EMAILS (একমাত্র যে ফাইলটা বদলাতে হবে)
- `app.js` — auth গার্ড, ডেটা লেয়ার (REST), ৮টি এন্টিটি, KPI, চার্ট

## চালানো
```bash
python3 -m http.server 8080 --directory admin   # → http://localhost:8080
```

## লাইভ করা
1. `config.js`-এ `SUPABASE_URL` ও `SUPABASE_ANON_KEY` বসান (অ্যাপের `lib/supabase_config.dart`-এর একই মান)।
2. Supabase SQL Editor-এ ড্যাশবোর্ডের Settings পেজের SQL চালান (`profiles.role`, `is_admin()`, admin read policies)।
3. `admin/` ফোল্ডার যেকোনো স্ট্যাটিক হোস্টে (Netlify / Vercel / Cloudflare Pages / Firebase Hosting) দিন।

config ফাঁকা থাকলে ড্যাশবোর্ড **ডেমো মোডে** চলে — ৮ জন খামারি, ১৩টি ব্যাচ,
~৮০০ দৈনিক রেকর্ড, ~৮০ খরচ, ~৬০ বিক্রয় স্যাম্পল দিয়ে, শুধু ব্রাউজার স্টোরেজে।

## অ্যাক্সেস নিয়ন্ত্রণ
`profiles.role = 'admin'` **অথবা** `config.js`-এর `ADMIN_EMAILS` তালিকায় ইমেইল থাকলে ঢুকতে পারবে;
নাহলে "প্রবেশাধিকার নেই" স্ক্রিন। Flutter অ্যাপের কোনো ফাইল বদলানো লাগে না।

## ভাষা
`i18n.js`-এ `en` ও `bn` দুটো ডিকশনারি আছে। ডিফল্ট **ইংরেজি**; টপবারের "বাংলা / EN"
বাটনে সুইচ হয় এবং পছন্দ `localStorage`-এ থাকে। নতুন ভাষা লাগলে ব্লক কপি করে
`window.RATELY_I18N.xx` যোগ করুন।

## খরচ কোথা থেকে আসে
`expenses` টেবিল নয় — আসল প্রতিদিনের খরচ থাকে **`daily_records`**-এ, ঠিক যে
কলামগুলো `lib/daily_record_screen.dart` লেখে:
`feed_cost · medicine_cost · vaccine_cost · labour_cost · electricity_cost ·
transport_cost · others_cost · total_cost`।
খতিয়ান `total_cost` যোগ করে (সেটাই bucket-গুলোর যোগফল), আর `expenses`-এর
ম্যানুয়াল সারিগুলো আলাদা সোর্স হিসেবে যোগ হয় — তাই দুইবার গোনা হয় না।

## এক্সেল এক্সপোর্ট
`SheetJS` CDN থেকে lazy-load হয়। প্রতিটি টেবিলে ⤓ বাটন, আর Settings/Overview-তে
সম্পূর্ণ ওয়ার্কবুক (Summary + Cost ledger + সব টেবিল)।

## টেবিল ম্যাপিং (কোড থেকে যাচাই করা)
`profiles · batches · daily_records · expenses · sales · weekly_weights · market_prices · batch_members`
(`ai_chat_messages`, `layer_daily_logs`, `bird_additions` অ্যাপে আছে কিন্তু অ্যাডমিন স্কোপের বাইরে রাখা হয়েছে)
