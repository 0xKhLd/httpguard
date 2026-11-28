# httpguard

Standalone FiveM resource that stops players from flooding your server with the spoofed `__cfx_internal:httpResponse` event.

## What happens

Cheat menus send the internal event `__cfx_internal:httpResponse` from the client with `TriggerServerEvent`. This event should only ever come from the server when an HTTP request finishes. Because every resource listens for it, each fake send hits all of them at once. When it's spammed, the server freezes and can crash.

You'll see it in your console like this:

```
[ script:qb-core] event __cfx_internal:httpResponse was not safe for net
[ citizen-server-impl] server thread hitch warning: timer interval of 6256 milliseconds
```

## What httpguard does

Any player who sends this event is dropped right away and banned in the `httpguard_bans` table. An alert is printed to the console and sent to Discord.

---

## الشرح

سكربت لحماية سيرفرات FiveM من الهكرات اللي ترسل الحدث `__cfx_internal:httpResponse` عشان تعلّق السيرفر أو تطيّحه.

### وش اللي يصير

الهكر يرسل هذا الحدث من جهازه بشكل متكرر. المفروض إن السيرفر بس هو اللي يشغّل هذا الحدث. وبما إن كل السكربتات تستقبله، كل رسالة توصل لها كلها مرة وحدة، فيصير لاق وتعليق إلى أن يطيح السيرفر.

### وش يسوي httpguard

أي لاعب يرسل هذا الحدث ينطرد على طول وينحفظ في جدول الباند `httpguard_bans`، ويوصل تنبيه في الكونسول والديسكورد.

---

## License

MIT License. Free to use, modify and share. Please keep the credit.

رخصة MIT: مجاني للاستخدام والتعديل والنشر، بشرط إنك تحتفظ بالحقوق.

https://discord.gg/UbFugvFcGH