import tempfile;
import from jaclang.testing.testing { JacTestClient }

test "health answers ok with the version" {
    client = JacTestClient.from_file(
        "apps/daemon/main.jac", base_path=tempfile.mkdtemp()
    );
    try {
        resp = client.post("/function/health");
        assert resp.status_code == 200 , f"status {resp.status_code}: {resp.text}";
        assert resp.data["result"] == {"status": "ok", "version": VERSION} , str(
            resp.data
        );
    } finally {
        client.close();
    }
}
