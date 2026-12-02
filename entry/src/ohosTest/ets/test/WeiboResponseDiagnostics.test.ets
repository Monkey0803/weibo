import { describe, it, expect } from '@ohos/hypium';
import { WeiboResponseDiagnostics } from '../../../main/ets/service/WeiboResponseDiagnostics';

export default function weiboResponseDiagnosticsTest() {
  describe('WeiboResponseDiagnostics', () => {
    it('reports_structure_without_response_values', 0, () => {
      const fingerprint: string = WeiboResponseDiagnostics.fingerprint(
        '{"ok":1,"data":{"comments":[{"id":"secret-comment-id","text":"private text"}],"max_id":7}}');
      expect(fingerprint.includes('data:object')).assertTrue();
      expect(fingerprint.includes('comments:array')).assertTrue();
      expect(fingerprint.includes('max_id:number')).assertTrue();
      expect(fingerprint.includes('secret-comment-id')).assertFalse();
      expect(fingerprint.includes('private text')).assertFalse();
    });

    it('uses_safe_marker_for_non_json_content', 0, () => {
      const fingerprint: string = WeiboResponseDiagnostics.fingerprint(
        '<html><body>account token should stay private</body></html>');
      expect(fingerprint).assertEqual('non-json');
      expect(fingerprint.includes('token')).assertFalse();
    });

    it('normalizes_dynamic_object_key_order', 0, () => {
      const first: string = WeiboResponseDiagnostics.fingerprint('{"b":2,"a":1}');
      const second: string = WeiboResponseDiagnostics.fingerprint('{"a":9,"b":8}');
      expect(first).assertEqual(second);
      expect(first).assertEqual('object{a:number,b:number}');
    });
    it('ignores_braces_colons_and_fake_keys_in_string_values', 0, () => {
      const nested: Record<string, Object> = {};
      nested['c'] = 'secret';
      const fields: Record<string, Object> = {};
      fields['a'] = 'private: {"fake":99}, [payload]';
      fields['b'] = nested;
      const content: string = JSON.stringify(fields);
      expect(WeiboResponseDiagnostics.fingerprint(content)).assertEqual('object{a:string,b:object{c:string}}');
    });

    it('retains_escaped_keys_and_own_prototype_named_fields', 0, () => {
      const fields: Record<string, Object> = {};
      fields['a"b'] = 1;
      fields['c\\d'] = true;
      expect(WeiboResponseDiagnostics.fingerprint(JSON.stringify(fields)))
        .assertEqual('object{a?b:number,c?d:boolean}');
      expect(WeiboResponseDiagnostics.fingerprint('{"__proto__":{"a":1},"constructor":null}'))
        .assertEqual('object{__proto__:object{a:number},constructor:null}');
    });

    it('keeps_shape_limits_and_never_logs_payload_values', 0, () => {
      const fields: Record<string, string> = {};
      for (let index: number = 0; index < 15; index++) { fields['field' + index.toString()] = 'private-payload'; }
      const result: string = WeiboResponseDiagnostics.fingerprint(JSON.stringify(fields));
      expect(result.includes(',+3}')).assertTrue();
      expect(result.includes('private-payload')).assertFalse();
      expect(WeiboResponseDiagnostics.fingerprint('{"a":{"b":{"secret":"private"}}}'))
        .assertEqual('object{a:object{b:object{secret}}}');
    });

    it('preserves_empty_arrays_primitives_and_duplicate_key_json_semantics', 0, () => {
      expect(WeiboResponseDiagnostics.fingerprint('[{"a":null}]')).assertEqual('array<object{a:null}>');
      expect(WeiboResponseDiagnostics.fingerprint('[]')).assertEqual('array<empty>');
      expect(WeiboResponseDiagnostics.fingerprint('{}')).assertEqual('object{}');
      expect(WeiboResponseDiagnostics.fingerprint('"private"')).assertEqual('string');
      expect(WeiboResponseDiagnostics.fingerprint('{"a":1,"a":"private"}')).assertEqual('object{a:string}');
      expect(WeiboResponseDiagnostics.fingerprint('  [{"a":0,"a":{"x":1}}]  '))
        .assertEqual('array<object{a:object{x}}>');
      expect(WeiboResponseDiagnostics.fingerprint(' {"a":1,"a":[{"x":true}]} '))
        .assertEqual('object{a:array<object{x}>}');
      expect(WeiboResponseDiagnostics.fingerprint('{"\\u0061":{"b":1}}'))
        .assertEqual('object{a:object{b:number}}');
    });

    it('keeps_valid_deep_json_structural_instead_of_reserializing_it', 0, () => {
      const content: string = '{"a":' + '['.repeat(1000) + '0' + ']'.repeat(1000) + '}';
      expect(WeiboResponseDiagnostics.fingerprint(content)).assertEqual('object{a:array<array>}');
    });

  });
}
