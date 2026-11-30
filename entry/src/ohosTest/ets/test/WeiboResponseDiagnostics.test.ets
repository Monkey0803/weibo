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
  });
}
