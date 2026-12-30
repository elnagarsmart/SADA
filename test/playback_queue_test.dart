import 'package:flutter_test/flutter_test.dart';
import 'package:sada/src/models.dart';
import 'package:sada/src/services/playback_queue.dart';

Recording _rec(String id) => Recording(
      id: id,
      ownerId: 'owner',
      title: 'تسجيل $id',
      storagePath: 'owner/$id/a.m4a',
    );

void main() {
  final queue = PlaybackQueue.instance;

  tearDown(queue.clear);

  test('a run walks the list in order and then stops', () {
    queue.start([_rec('a'), _rec('b'), _rec('c')]);
    expect(queue.current?.id, 'a');
    expect(queue.advance()?.id, 'b');
    expect(queue.advance()?.id, 'c');
    // Past the end the queue clears itself: nothing plays that was not chosen.
    expect(queue.advance(), isNull);
    expect(queue.isActive, isFalse);
  });

  test('starting at a position keeps the rest of the list', () {
    queue.start([_rec('a'), _rec('b'), _rec('c')], at: 1);
    expect(queue.current?.id, 'b');
    expect(queue.hasNext, isTrue);
    expect(queue.advance()?.id, 'c');
    expect(queue.hasNext, isFalse);
  });

  test('removing a recording that already played does not skip the next one', () {
    queue.start([_rec('a'), _rec('b'), _rec('c')]);
    queue.advance(); // now on b
    queue.remove('a');
    expect(queue.current?.id, 'b');
    expect(queue.advance()?.id, 'c');
  });

  test('removing the current recording moves to what follows it', () {
    queue.start([_rec('a'), _rec('b'), _rec('c')]);
    queue.remove('a');
    expect(queue.current?.id, 'b');
  });

  test('an empty list is not an active queue', () {
    queue.start(const []);
    expect(queue.isActive, isFalse);
    expect(queue.current, isNull);
    expect(queue.advance(), isNull);
  });

  test('one recording runs once and stops', () {
    queue.start([_rec('only')]);
    expect(queue.current?.id, 'only');
    expect(queue.hasNext, isFalse);
    expect(queue.advance(), isNull);
    expect(queue.isActive, isFalse);
  });
}
