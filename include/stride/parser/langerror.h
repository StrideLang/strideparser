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
                      // previous tick's value: tokens {entity, writer line}
    SeveralWriters,   // two streams in one module or domain write the same
                      // entity; the one written last wins: tokens {entity,
                      // the other writer's line}
    None
  } ErrorType;

  // Warnings point at code that compiles but may not do what was meant
  typedef enum { Error, Warning } Severity;

  ErrorType type;
  Severity severity{Error};
  std::vector<std::string> errorTokens;
  std::string filename;
  int lineNumber;
  int columnNumber{-1};
  int endLineNumber{-1};
  int endColumnNumber{-1};

  std::string getErrorText() const;
  // The message alone, without the file and line getErrorText starts with
  std::string getMessage() const;
};
} // namespace strd

#endif // LANGERROR_H
