from app.services.rate_limit import allow_message, reset_key


def test_allow_message_sliding_window():
    reset_key("t1")
    assert allow_message("t1", 2, now=100.0) is True
    assert allow_message("t1", 2, now=100.1) is True
    assert allow_message("t1", 2, now=100.2) is False
    assert allow_message("t1", 2, now=101.1) is True


def test_allow_message_zero_limit_disabled():
    reset_key("t2")
    assert allow_message("t2", 0, now=1.0) is True
    assert allow_message("t2", 0, now=1.0) is True
