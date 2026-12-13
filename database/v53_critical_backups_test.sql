with cases(label,a,b,expected) as (values
 ('delete one','{"quotes":[{"id":1},{"id":2}]}','{"quotes":[{"id":2}]}','{"quotes":1}'),
 ('edit','{"quotes":[{"id":1,"x":1}]}','{"quotes":[{"id":1,"x":2}]}','{}'),
 ('add','{"quotes":[{"id":1}]}','{"quotes":[{"id":1},{"id":2}]}','{}'),
 ('replace id','{"quotes":[{"id":1}]}','{"quotes":[{"id":2}]}','{"quotes":1}'),
 ('multiple modules','{"quotes":[{"id":1}],"temperaOrders":[{"id":"a"}]}','{"quotes":[],"temperaOrders":[]}','{"quotes":1,"temperaOrders":1}'),
 ('missing module','{"quotes":[{"id":1}]}','{}','{"quotes":1}'),
 ('duplicate history','{"scrapHistory":[{"id":"a"},{"id":"a"}]}','{"scrapHistory":[{"id":"a"}]}','{"scrapHistory":1}'),
 ('duplicate ids','{"quotes":[{"id":1},{"id":1}]}','{"quotes":[{"id":1}]}','{"quotes":1}'),
 ('reorder','{"quotes":[{"id":1},{"id":2}]}','{"quotes":[{"id":2},{"id":1}]}','{}'),
 ('unknown module','{"future":[{"id":"a"}]}','{"future":[]}','{"future":1}'),
 ('malformed new module','{"quotes":[{"id":1}]}','{"quotes":null}','{"quotes":1}')
 )
 select label,private.cpvidros_v53_removed(a::jsonb,b::jsonb)=expected::jsonb passed from cases order by label;