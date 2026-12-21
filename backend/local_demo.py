"""Run against an already installed local model. No saved data or external API."""
import os
import secrets
from unittest.mock import patch
import main

def demo():
    token=secrets.token_urlsafe(40)
    with patch.dict(os.environ,FM_AI_PROVIDER='ollama',FM_REPORT_TOKEN=token,
                    FM_AI_MODEL=os.getenv('FM_AI_MODEL') or 'qwen2.5:1.5b'):
        for code,question in [(503,'What should I verify for service 1?'),(429,'How can I avoid repeated failures?')]:
            report=main.Inquiry(services=[main.Summary(checks=10,breaches=2,p95=280,last=code,active=True)],questions=[question])
            result=main.investigate(report,'Bearer '+token)
            assert result['answer'].strip() and result['references']
            print('Synthetic HTTP',code, result['engine'])
            print(result['answer'])
            words=result['answer'].lower()
            assert '280' not in words and 'slow response' not in words, 'Unsupported latency inference'
            expected=('log','upstream') if code==503 else ('rate','retry-after','requests','polling')
            assert str(code) in words and any(term in words for term in expected), 'Missing status-specific guidance'
            print('Evidence:',*result['references'],sep='\n')
if __name__=='__main__':
    demo()
