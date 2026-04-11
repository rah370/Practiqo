from app.services.geometry import (
    angle_degrees_at_b,
    debug_pose_angles,
    landmark_by_type,
    pose_stats,
)


def test_angle_right_angle():
    a = (0.0, 0.0)
    b = (0.0, 1.0)
    c = (1.0, 1.0)
    assert 85 < angle_degrees_at_b(a, b, c) <= 90


def test_landmark_alias_mlkit():
    pose = [
        {"type": "leftShoulder", "x": 0, "y": 0, "likelihood": 0.9},
        {"type": "leftElbow", "x": 1, "y": 0, "likelihood": 0.9},
        {"type": "leftWrist", "x": 1, "y": 1, "likelihood": 0.9},
    ]
    assert landmark_by_type(pose, "left_elbow") is not None
    assert debug_pose_angles(pose).get("left_elbow_deg") is not None


def test_pose_stats():
    n, avg = pose_stats([{"likelihood": 0.5}, {"likelihood": 0.7}])
    assert n == 2
    assert abs(avg - 0.6) < 0.01
