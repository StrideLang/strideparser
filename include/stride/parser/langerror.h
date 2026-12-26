/*
    Stride is licensed under the terms of the 3-clause BSD license.

    Copyright (C) 2017. The Regents of the University of California.
    All rights reserved.
    Redistribution and use in source and binary forms, with or without
    modification, are permitted provided that the following conditions are met:

        Redistributions of source code must retain the above copyright notice,
        this list of conditions and the following disclaimer.

        Redistributions in binary form must reproduce the above copyright
        notice, this list of conditions and the following disclaimer in the
        documentation and/or other materials provided with the distribution.

        Neither the name of the copyright holder nor the names of its
        contributors may be used to endorse or promote products derived from
        this software without specific prior written permission.

    THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
    AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
    IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
    ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
    LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
    CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
    SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
    INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
    CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
    ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
    POSSIBILITY OF SUCH DAMAGE.

    Authors: Andres Cabrera and Joseph Tilbian
*/

#ifndef LANGERROR_H
#define LANGERROR_H

#include <string>
#include <vector>

namespace strd {
class LangError {
public:
  LangError();

  typedef enum {
    Syntax,
    UnknownType,
    InvalidType,
    InvalidPort,
    InvalidPortType,
    InvalidIndexType,
    ArraySizeMismatch,
    ArrayIndexOutOfBounds,
    DuplicateSymbol,
    InconsistentList,
    StreamMemberSizeMismatch,
    UndeclaredSymbol,
    SystemError,
    UnknownPlatform,
    SystemRedefinition,
    UnresolvedRate,
    ConstraintFail,
    ReadOnlyPort,
    UnresolvedType,
    ShadowedSymbol,
    InvalidDataType,
    LossyConversion,
    IgnoredRateInOneShotDomain,
    ConstantWrittenTwice,
    UnsizedPort,
    ReactionMainInput,
    PrivatePort,
    HeaderPortsWithPortsProperty,
    CodeWithEntitiesOrStreams,
    InvalidLiteral,
    UndeclaredFeature,
    InvalidFeatureVariant,
    NonExhaustiveProperty,
    AmbiguousProperty,
    InheritedFinalType,
    InvalidCrossDomainAccess,
    ScalarCallToArray,
    InvalidHardware, // a gpioPin or board doesn't fit the hardware: the
                     // message is errorTokens[0]
    MissingDomainResource,
    ExclusiveResourceConflict,
    ResourceInstanceLimitExceeded,
    PioInstructionOverflow, // tokens {domain, instructions, resource,
                            // its instructionMemory}
    FrameworkSupport, // a framework's support level has `warn: on`: tokens
                      // {framework, level, note}
    UncheckedMemberType, // a member access whose property allows _Any: tokens
                         // {member access, entity type, port}
    DefaultNotReady, // a default taken from a constant that has no value
                     // before defaults apply: tokens {entity, constant}
    NamedDomainInLibrary, // library code that names a domain outright:
                          // tokens {entity, domain}
    ConflictingResourceUse, // two resources a program uses where one lists
                            // the other in `excludes`: tokens {operation,
                            // resource, other resource, other operation,
                            // where the other is used}
    PreviousTickRead, // a stream reads an entity that a stream below it in
                      // the same module or domain writes, so it reads the
                      // previous tick's value: tokens {entity, writer line,
                      // the lines that keep it from moving below the writer,
                      // empty when it can move (see moveBelowLine)}
    OtherRateRead,    // a stream reads an entity a stream at another rate
                      // writes: tokens {entity, writer line, writer rate,
                      // reader rate, which value it sees}
    SeveralWriters,   // two streams in one module or domain write the same
                      // entity; the one written last wins: tokens {entity,
                      // the other writer's line}
    TriggerSetBelow,  // a stream reads a trigger that a stream below it
                      // turns on; the trigger is off again at the end of
                      // the tick, so the reader never sees it on: tokens
                      // {trigger, writer line}
    GuardSeesEntryNextTick, // onEntry or onTransition writes what the guard
                            // of a triggerOnGuard transition reads; the guard
                            // sees it a tick later: tokens {entity, hook,
                            // transition, guard line, entered state}
    GuardBeforeProcess, // onProcess writes what a guard reads; guards run
                        // first, so they see the previous tick's value:
                        // tokens {entity, state, transition, guard line}
    ParentGuardReadsChild, // a parent's updateGuard reads what a child's
                           // updateGuard writes; the parent's runs first:
                           // tokens {entity, parent, child, writer line}
    SameGuard, // two transitions out of one state with the same guard, the
               // first triggerOnGuard, so it always wins: tokens {first,
               // second, second's line, state}
    PreviousOnPortEntity, // .previous used on a module port entity: tokens
                          // {entity, module}
    PersistentOnPortEntity, // persistent: on set on a module port entity:
                            // tokens {entity, module}
    PersistentInStatelessContainer, // persistent: on set on an entity inside a
                                    // reaction or loop: tokens {entity,
                                    // containerKind, containerName}
    PreviousInStatelessContainer, // .previous used on a local entity inside a
                                  // reaction or loop: tokens {entity,
                                  // containerKind, containerName}
    PreviousAfterWrite, // .previous read after a write to the same entity in
                        // the same container: tokens {entity, writerLine}
    TerminateWhenNeverWritten, // a loop with no iterator or sequence whose
                               // terminateWhen switch, one of its own
                               // entities, no stream in it writes, so only
                               // maxIterations stops it: tokens {switch, loop}
    LoopReliesOnIterationCap, // a loop with no iterator, sequence or written
                              // maxIterations: only its terminateWhen ends
                              // it, so it gets the default cap. A warning:
                              // tokens {loop, switch, cap}
    None
  } ErrorType;

  // Warnings point at code that compiles but may not do what was meant;
  // notes say something about the code worth knowing
  typedef enum { Error, Warning, Info } Severity;

  ErrorType type;
  Severity severity{Error};
  std::vector<std::string> errorTokens;
  std::string filename;
  int lineNumber;
  int columnNumber{-1};
  int endLineNumber{-1};
  int endColumnNumber{-1};
  // A fix the warning offers: move the stream at lineNumber to just below
  // the stream at this line, which changes no value but the one the warning
  // is about. -1 when there is none.
  int moveBelowLine{-1};

  std::string getErrorText() const;
  // The message alone, without the file and line getErrorText starts with
  std::string getMessage() const;
};
} // namespace strd

#endif // LANGERROR_H
