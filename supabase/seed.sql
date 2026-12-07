insert into public.alerts (id,title,claim,explanation,verification,published_at,fictional)
values ('71000000-0000-4000-8000-000000000001','Une bibliothèque de nuages ?',
  'Un atelier imaginaire prête des nuages en boîte.',
  'Exercice fictif. L’affiche porte la mention « atelier imaginaire ».','unverified',now(),true)
on conflict (id) do nothing;

insert into public.challenges (id,prompt,reviewed_answer,published_at)
values ('71000000-0000-4000-8000-000000000002',
  'Exercice fictif : une capture sans lien promet des livres gratuits demain. Comment vérifier ?',
  'Retrouve une annonce datée de la bibliothèque et demande une confirmation par un canal officiel.',now())
on conflict (id) do nothing;
