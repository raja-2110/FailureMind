import json
import os
import secrets
import unittest
from unittest.mock import patch
from fastapi.testclient import TestClient
import main

class LocalTests(unittest.TestCase):
    def setUp(self):
        self.token=secrets.token_hex(32)
        self.auth={'Authorization':'Bearer '+self.token}
        self.body={'services':[dict(checks=4,breaches=2,last=503,p95=250,active=True)],'questions':['Why?', 'How do I verify recovery?']}
        self.client=TestClient(main.app)
        env=patch.dict(os.environ,FM_REPORT_TOKEN=self.token,FM_AI_PROVIDER='ollama',
                       FM_AI_MODEL='qwen2.5:0.5b',FM_AI_ENDPOINT='https://unused.example/chat',FM_AI_KEY='unused')
        env.start()
        self.addCleanup(env.stop)

    @patch('http.client.HTTPConnection')
    def test_only_local_numeric_request(self,conn):
        path='/api/v1/investigate'
        self.assertEqual(self.client.post(path,json=self.body).status_code,401)
        conn.assert_not_called()
        res=conn.return_value.getresponse.return_value
        res.status=200
        res.read.return_value=b'{"choices":[{"message":{"content":"Compare logs"}}]}'
        data=self.client.post(path,headers=self.auth,json=self.body).json()
        self.assertIn('S1 [SERVER]',data['references'][0])
        conn.assert_called_once_with('127.0.0.1',11434,timeout=90)
        args=conn.return_value.request.call_args.args
        self.assertNotIn('Authorization',args[3])
        self.assertNotIn(self.token.encode(),args[2])
        self.assertIn('[RECOVERY]',json.loads(args[2])['messages'][1]['content'])
        user=json.loads(args[2])['messages'][1]['content']
        self.assertIn('HTTP 503',user)
        self.assertNotIn('250',user)
        self.assertIn('Why?',user)
        self.assertIn('How do I verify recovery?',user)

    @patch('http.client.HTTPConnection')
    def test_measured_status_survives_model_omission(self, conn):
        res = conn.return_value.getresponse.return_value
        res.status = 200
        res.read.return_value = b'{"choices":[{"message":{"content":"Check Retry-After."}}]}'
        self.body['services'] = [dict(checks=2, breaches=1, last=n, p95=250, active=True) for n in (429, 0)]
        data = self.client.post('/api/v1/investigate', headers=self.auth, json=self.body).json()
        self.assertEqual(data['answer'], 'S1 HTTP 429, S2 no HTTP response\n\nCheck Retry-After.')

    @patch('http.client.HTTPConnection')
    def test_no_cloud_fallback(self,conn):
        conn.side_effect=ConnectionRefusedError
        with patch('http.client.HTTPSConnection') as cloud:
            self.assertEqual(self.client.post('/api/v1/investigate',headers=self.auth,json=self.body).status_code,502)
            cloud.assert_not_called()
        with patch.dict(os.environ,FM_AI_MODEL='test:cloud'):
            self.assertEqual(self.client.post('/api/v1/investigate',headers=self.auth,json=self.body).status_code,503)

    def test_retrieval(self):
        for code,tag in [(0,'NET'),(403,'AUTH'),(429,'RATE'),(301,'REDIRECT'),(404,'ROUTE'),(502,'SERVER'),(200,'TIMING')]:
            self.body['services'][0]['last']=code
            self.assertIn('['+tag+']',main.retrieve(main.Inquiry(**self.body))[0])
