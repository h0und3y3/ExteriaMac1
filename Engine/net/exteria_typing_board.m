#import "exteria_typing_board.h"

#import "exteria_typing.h"

NSString *const ExteriaTypingDidChangeNotification =
    @"ExteriaTypingDidChangeNotification";

static NSString *const TypingKindKey = @"kind";
static NSString *const TypingPeerKey = @"peer";
static NSString *const TypingUserKey = @"user";
static NSString *const TypingTopKey = @"top";
static NSString *const TypingActionKey = @"action";
static NSString *const TypingNameKey = @"name";
static NSString *const TypingExpiryKey = @"expiry";

@interface ExteriaTypingBoard ()
- (void)applyTypingNote:(NSDictionary *)info;
- (void)typingTimerFired:(NSTimer *)timer;
@end

@implementation ExteriaTypingBoard

- (id)init {
    self = [super init];
    if (self) {
        _entries = [[NSMutableArray alloc] init];
        _timerSet = NO;
    }
    return self;
}

- (void)dealloc {
    [_entries removeAllObjects];
}

- (void)noteKind:(int32_t)kind
            peer:(long long)peer
            user:(long long)user
          action:(int)action
             top:(int32_t)top {
    [self noteKind:kind peer:peer user:user action:action top:top name:nil];
}

- (void)noteKind:(int32_t)kind
            peer:(long long)peer
            user:(long long)user
          action:(int)action
             top:(int32_t)top
            name:(NSString *)name {

    if (kind < 1 || kind > 3 || peer <= 0 || user < 0 || top < 0)
        return;

    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithInt:kind], TypingKindKey,
        [NSNumber numberWithLongLong:peer], TypingPeerKey,
        [NSNumber numberWithLongLong:user], TypingUserKey,
        [NSNumber numberWithInt:top], TypingTopKey,
        [NSNumber numberWithInt:action], TypingActionKey,
        name ? name : (id)[NSNull null], TypingNameKey,
        nil];

    [self performSelectorOnMainThread:@selector(applyTypingNote:)
                           withObject:info
                        waitUntilDone:NO];
}

- (void)applyTypingNote:(NSDictionary *)info {
    int32_t kind = [[info objectForKey:TypingKindKey] intValue];
    long long peer = [[info objectForKey:TypingPeerKey] longLongValue];
    long long user = [[info objectForKey:TypingUserKey] longLongValue];
    int32_t top = [[info objectForKey:TypingTopKey] intValue];
    int action = [[info objectForKey:TypingActionKey] intValue];

    NSString *name = [info objectForKey:TypingNameKey];
    if ((id)name == [NSNull null])
        name = nil;

    NSUInteger i;
    NSMutableDictionary *entry = nil;

    for (i = 0; i < [_entries count]; ++i) {
        NSDictionary *candidate = [_entries objectAtIndex:i];

        if ([[candidate objectForKey:TypingKindKey] intValue] == kind &&
            [[candidate objectForKey:TypingPeerKey] longLongValue] == peer &&
            [[candidate objectForKey:TypingUserKey] longLongValue] == user &&
            [[candidate objectForKey:TypingTopKey] intValue] == top) {
            entry = (NSMutableDictionary *)candidate;
            break;
        }
    }

    if (action == EXTERIA_TYPING_CANCEL) {
        if (entry) {
            [_entries removeObject:entry];
            [self postTypingChangeForKind:kind peer:peer top:top];
        }
        return;
    }

    if (action < EXTERIA_TYPING_TEXT || action > EXTERIA_TYPING_OTHER)
        return;

    if (!entry) {
        entry = [NSMutableDictionary dictionary];
        [entry setObject:[NSNumber numberWithInt:kind] forKey:TypingKindKey];
        [entry setObject:[NSNumber numberWithLongLong:peer] forKey:TypingPeerKey];
        [entry setObject:[NSNumber numberWithLongLong:user] forKey:TypingUserKey];
        [entry setObject:[NSNumber numberWithInt:top] forKey:TypingTopKey];
        [_entries addObject:entry];
    }

    [entry setObject:[NSNumber numberWithInt:action] forKey:TypingActionKey];
    [entry setObject:[NSDate dateWithTimeIntervalSinceNow:6.0]
              forKey:TypingExpiryKey];

    if (name)
        [entry setObject:name forKey:TypingNameKey];

    if (!_timerSet) {
        _timerSet = YES;
        [NSTimer scheduledTimerWithTimeInterval:1.0
                                         target:self
                                       selector:@selector(typingTimerFired:)
                                       userInfo:nil
                                        repeats:YES];
    }

    [self postTypingChangeForKind:kind peer:peer top:top];
}

- (void)postTypingChangeForKind:(int32_t)kind
                           peer:(long long)peer
                            top:(int32_t)top {
    NSDictionary *info = [NSDictionary dictionaryWithObjectsAndKeys:
        [NSNumber numberWithInt:kind], TypingKindKey,
        [NSNumber numberWithLongLong:peer], TypingPeerKey,
        [NSNumber numberWithInt:top], TypingTopKey,
        nil];

    [[NSNotificationCenter defaultCenter]
        postNotificationName:ExteriaTypingDidChangeNotification
                      object:self
                    userInfo:info];
}

- (void)typingTimerFired:(NSTimer *)timer {
    NSDate *now = [NSDate date];
    NSMutableArray *changed = [NSMutableArray array];

    NSUInteger i = 0;
    while (i < [_entries count]) {
        NSDictionary *entry = [_entries objectAtIndex:i];
        NSDate *expiry = [entry objectForKey:TypingExpiryKey];

        if ([expiry compare:now] != NSOrderedDescending) {
            NSDictionary *change = [NSDictionary dictionaryWithObjectsAndKeys:
                [entry objectForKey:TypingKindKey], TypingKindKey,
                [entry objectForKey:TypingPeerKey], TypingPeerKey,
                [entry objectForKey:TypingTopKey], TypingTopKey,
                nil];

            [changed addObject:change];
            [_entries removeObjectAtIndex:i];
        } else {
            ++i;
        }
    }

    for (i = 0; i < [changed count]; ++i) {
        NSDictionary *change = [changed objectAtIndex:i];
        [self postTypingChangeForKind:
            [[change objectForKey:TypingKindKey] intValue]
                                  peer:
            [[change objectForKey:TypingPeerKey] longLongValue]
                                   top:
            [[change objectForKey:TypingTopKey] intValue]];
    }

    if ([_entries count] == 0) {
        _timerSet = NO;
        [timer invalidate];
    }
}

static BOOL TypingEntryMatchesDialog(NSDictionary *entry, ExteriaDialog *dialog) {
    if ([[entry objectForKey:TypingKindKey] intValue] != dialog.peerKind)
        return NO;

    if ([[entry objectForKey:TypingPeerKey] longLongValue] != dialog.peerId)
        return NO;

    int32_t top = [[entry objectForKey:TypingTopKey] intValue];

    if (dialog.topicId == 0)
        return top == 0;

    return top == 0 || top == dialog.topicId;
}

BOOL ExteriaTypingChangeConcerns(NSNotification *note, ExteriaDialog *dialog) {
    if (!note || !dialog)
        return NO;

    NSDictionary *info = [note userInfo];

    NSNumber *kind = [info objectForKey:TypingKindKey];
    NSNumber *peer = [info objectForKey:TypingPeerKey];

    /* A notification without a chat concerns every dialog. */
    if (!kind || !peer)
        return YES;

    return [kind intValue] == dialog.peerKind &&
           [peer longLongValue] == dialog.peerId;
}

- (NSArray *)namesInDialog:(ExteriaDialog *)dialog {
    if (!dialog)
        return [NSArray array];

    NSMutableArray *names = [NSMutableArray array];

    NSUInteger i;
    for (i = 0; i < [_entries count]; ++i) {
        NSDictionary *entry = [_entries objectAtIndex:i];

        if (!TypingEntryMatchesDialog(entry, dialog))
            continue;

        NSString *name = [entry objectForKey:TypingNameKey];
        if (name && [name length] > 0)
            [names addObject:name];
    }

    return [NSArray arrayWithArray:names];
}

- (NSUInteger)countInDialog:(ExteriaDialog *)dialog {
    if (!dialog)
        return 0;

    NSUInteger count = 0;
    NSUInteger i;

    for (i = 0; i < [_entries count]; ++i) {
        if (TypingEntryMatchesDialog([_entries objectAtIndex:i], dialog))
            ++count;
    }

    return count;
}

- (int)actionInDialog:(ExteriaDialog *)dialog {
    if (!dialog)
        return EXTERIA_TYPING_CANCEL;

    NSUInteger i;
    for (i = 0; i < [_entries count]; ++i) {
        NSDictionary *entry = [_entries objectAtIndex:i];

        if (TypingEntryMatchesDialog(entry, dialog))
            return [[entry objectForKey:TypingActionKey] intValue];
    }

    return EXTERIA_TYPING_CANCEL;
}

@end
