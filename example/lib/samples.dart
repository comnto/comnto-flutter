// Stored comment bodies mixing Arabic and English, for the composer screen's
// sample loader.

const _rel = 'target="_blank" rel="noopener noreferrer nofollow"';

const sampleBodies = {
  '1. Pure Arabic':
      '<p>مرحبا بكم في التعليقات، هذا نص عربي بالكامل.</p>'
      '<p>سطر فيه <strong>خط عريض</strong> و<em>مائل</em> و<u>تسطير</u>.</p>'
      '<p>سطر أول<br />سطر ثانٍ في الفقرة نفسها</p>',
  '2. Arabic starting with an English word':
      '<p>Flutter إطار عمل رائع لبناء التطبيقات.</p>'
      '<p>React أو Vue؟ <s>الاختيار سهل</s> الاختيار صعب.</p>'
      '<p>هذا السطر يبدأ بالعربية ثم Flutter ثم عربي.</p>',
  '3. Digits and an @-handle first':
      '<p>@sam شكراً على الرد!</p>'
      '<p>2026 كانت سنة جيدة، وحصلنا على 15 تعليقاً.</p>'
      '<p>١٢٣ أرقام هندية في البداية.</p>'
      '<p>123 456</p>',
  '4. Link and spoiler':
      '<p>شاهد <a href="https://example.com/ar" $_rel>الموقع</a> للتعليقات.</p>'
      '<p>تحذير: <mark>البطل يموت في النهاية</mark> 😅</p>'
      '<p></p>'
      '<p>English paragraph with a <a href="https://example.com/?a=1&amp;b=2" $_rel>link</a>'
      ' and a <mark><strong>bold spoiler</strong></mark>.</p>'
      '<p>كلمة <strong><em>عريضة مائلة</em></strong> ثم <code>inline_code()</code> هنا.</p>',
  '5. Code block with Arabic around it':
      '<p>جرّب هذا الكود وأخبرني بالنتيجة:</p>'
      '<pre><code>// تعليق بالعربية\n'
      "final name = 'ضيف';\n"
      'if (a &lt; b &amp;&amp; c &gt; d) {\n'
      '  print(name);\n'
      '}</code></pre>'
      '<p>استخدم <code>print</code> للتجربة.</p>',
};
