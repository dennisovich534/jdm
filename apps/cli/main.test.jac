import from contextlib { redirect_stdout }
import from io { StringIO }

test "version prints the shared version" {
    out = StringIO();
    with redirect_stdout(out) {
        code = main(["version"]);
    }
    assert code == 0;
    assert out.getvalue().strip() == f"jdm {VERSION}" , out.getvalue();
}
