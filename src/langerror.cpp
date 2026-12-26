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

#include "stride/parser/langerror.h"

#include <sstream>

using namespace strd;

LangError::LangError() {}

static std::string typeErrorText(LangError::ErrorType type,
                                 const std::vector<std::string> &errorTokens) {
  std::string errorText;
  switch (type) {
  case LangError::Syntax: {
    std::string token = (!errorTokens.empty() && !errorTokens[0].empty())
                            ? errorTokens[0]
                            : "UNKNOWN";
    if (token.size() <= 1 && token != "UNKNOWN") {
      errorText += "Syntax Error: Unexpected character '" + token + "'";
    } else {
      errorText += "Syntax Error: Unexpected token '" + token + "'";
    }
  } break;
  case LangError::UnknownType:
    errorText +=
        "Unknown Type Error. Type '" + errorTokens[0] + "' not recognized.";
    break;
  case LangError::InvalidType:
    errorText += "Invalid Type: '" + errorTokens[0] + "'";
    break;
  case LangError::InvalidDataType:
    errorText +=
        "Invalid Data Type '" + errorTokens[0] + "'. " + errorTokens[1];
    break;
  case LangError::InvalidLiteral:
    errorText += "Invalid literal '" + errorTokens[0] + "'. " + errorTokens[1];
    break;
  case LangError::InvalidIndexType:
    errorText += "Invalid index type.";
    break;
  case LangError::ArraySizeMismatch:
    errorText += "Array Size Mismatch Error";
    break;
  case LangError::ArrayIndexOutOfBounds:
    errorText += "Array Index out of Range Error";
    break;
  case LangError::InconsistentList:
    errorText += "Inconsistent List Error";
    break;
  case LangError::LossyConversion:
    errorText += "Conversion from '" + errorTokens[0] + "' to '" +
                 errorTokens[1] + "' " + errorTokens[2];
    break;
  case LangError::UnresolvedType:
    errorText += "Can't resolve the data type of '" + errorTokens[0] +
                 "'. The output type of '" + errorTokens[1] +
                 "' comes from its output port. Declare '" + errorTokens[0] +
                 "' with a type";
    break;
  case LangError::InheritedFinalType:
    errorText +=
        "Type '" + errorTokens[0] + "' is final and cannot be inherited from";
    break;
  default:
    break;
  }
  return errorText;
}

static std::string portErrorText(LangError::ErrorType type,
                                 const std::vector<std::string> &errorTokens) {
  std::string errorText;
  switch (type) {
  case LangError::InvalidPort:
    errorText += "Invalid Port '" + errorTokens[1] + "' for type '" +
                 errorTokens[0] + "'";
    break;
  case LangError::ReadOnlyPort:
    errorText += "Port '" + errorTokens[1] + "' of type '" + errorTokens[0] +
                 "' is read only. It is set by the compiler";
    break;
  case LangError::InvalidPortType:
    errorText += "Invalid port type Error. Port '" + errorTokens[1] +
                 "' in Entity '" + errorTokens[0] + "' expects '" +
                 errorTokens[3] + "'" + "' given '" + errorTokens[2] + "'";
    break;
  case LangError::PrivatePort:
    errorText += "Port '" + errorTokens[1] + "' of type '" + errorTokens[0] +
                 "' is private and cannot be accessed externally";
    break;
  case LangError::UnsizedPort:
    errorText += "'" + errorTokens[0] + "()' takes the size of its " +
                 errorTokens[1] + " from " + errorTokens[2] + " (" +
                 errorTokens[3] + ".size), so " + errorTokens[4];
    break;
  case LangError::HeaderPortsWithPortsProperty:
    errorText += errorTokens[0] + " '" + errorTokens[1] +
                 "' declares ports in its header and cannot also declare "
                 "'ports' in its body";
    break;
  case LangError::ReactionMainInput:
    errorText += errorTokens[0] + " '" + errorTokens[1] +
                 "' declares the main input port '" + errorTokens[2] +
                 "'. The input of a reaction or an action is the trigger that "
                 "runs it, which also sets the domain it runs in (a switch "
                 "converts to a trigger): pass values through property ports, "
                 "or make it a module";
    break;
  case LangError::CodeWithEntitiesOrStreams:
    errorText += errorTokens[0] + " '" + errorTokens[1] +
                 "' specifies 'code' and cannot also specify '" +
                 errorTokens[2] + "' in its body";
    break;
  case LangError::StreamMemberSizeMismatch:
    errorText += "Stream size mismatch. '" + errorTokens[1] + "' provides " +
                 errorTokens[0] + "outs , " + errorTokens[2] + " expected.";
    break;
  case LangError::NamedDomainInLibrary:
    errorText += "'" + errorTokens[0] + "' is in domain '" + errorTokens[1] +
                 "' by name: library code takes its domain from a port "
                 "(OutputPort.domain). Domains are named by frameworks and "
                 "programs";
    break;
  case LangError::DefaultNotReady:
    errorText += "'" + errorTokens[0] + "' takes its default from constant '" +
                 errorTokens[1] +
                 "', which has no value when defaults are set. Give '" +
                 errorTokens[1] +
                 "' a value, or fill it in a top-level stream or a domain's "
                 "onLoad";
    break;
  case LangError::UncheckedMemberType:
    errorText += "'" + errorTokens[0] + "' can hold any type, so port '" +
                 errorTokens[2] + "' in Entity '" + errorTokens[1] +
                 "' takes it unchecked";
    break;
  case LangError::ScalarCallToArray:
    errorText += "Single-output call '" + errorTokens[0] +
                 "()' feeds array '" + errorTokens[1] + "' (" +
                 errorTokens[2] +
                 " elements) without iterating; use a loop with an iterator "
                 "to fill each element.";
    break;
  default:
    break;
  }
  return errorText;
}

static std::string symbolErrorText(LangError::ErrorType type,
                                   const std::vector<std::string> &errorTokens) {
  std::string errorText;
  switch (type) {
  case LangError::DuplicateSymbol:
    errorText += "Duplicate Symbol Error. '" + errorTokens[0] +
                 "' redefined in " + errorTokens[1] + ":" + errorTokens[2] + "";
    break;
  case LangError::ShadowedSymbol:
    errorText += "Shadowed Symbol Error. '" + errorTokens[0] + "' in '" +
                 errorTokens[1] + "' hides the declaration in " +
                 errorTokens[2] + ":" + errorTokens[3];
    break;
  case LangError::UndeclaredSymbol:
    errorText += "Undeclared Symbol '" + errorTokens[0] + "'";
    break;
  case LangError::SystemError:
    errorText += "Undeclared Symbol '" + errorTokens[0] + "'";
    break;
  case LangError::UnknownPlatform:
    errorText += "Unknown Platform '" + errorTokens[0] + "'";
    break;
  case LangError::ConstantWrittenTwice:
    errorText += "Constant '" + errorTokens[0] +
                 "' is written once and is already written by " +
                 errorTokens[1];
    break;
  case LangError::IgnoredRateInOneShotDomain:
    errorText += "Rate on '" + errorTokens[0] +
                 "' has no effect in one-shot domain '" + errorTokens[1] + "'";
    break;
  case LangError::UnresolvedRate:
    errorText += "Rate Unresolved for '" + errorTokens[0] + "'";
    break;
  case LangError::ConstraintFail:
    errorText += errorTokens[3] + " [Failed Constraint in Module '" +
                 errorTokens[0] + "' in " + errorTokens[1] + ":" +
                 errorTokens[2] + "]";
    break;
  case LangError::InvalidHardware:
    errorText += errorTokens.empty() ? std::string("Invalid hardware")
                                     : errorTokens[0];
    break;
  case LangError::UndeclaredFeature:
    errorText += "Undeclared feature symbol '" + errorTokens[0] + "'";
    break;
  case LangError::InvalidFeatureVariant:
    errorText += "'" + errorTokens[1] +
                 "' is not a valid variant of feature '" + errorTokens[0] + "'";
    break;
  case LangError::NonExhaustiveProperty:
    errorText += "Non-exhaustive conditional property value for '" +
                 errorTokens[0] + "'";
    break;
  case LangError::AmbiguousProperty:
    errorText += "Ambiguous conditional property value for '" + errorTokens[0] +
                 "': multiple conditions matched";
    break;
  case LangError::InvalidCrossDomainAccess:
    errorText += "Signal '" + errorTokens[0] + "' in domain '" +
                 errorTokens[1] + "' cannot be accessed from domain '" +
                 errorTokens[2] +
                 "': domains do not share a common parent domain or connection";
    break;
  case LangError::MissingDomainResource:
    errorText += "'" + errorTokens[0] + "' requires resource '" +
                 errorTokens[1] + "', which is not provided by domain '" +
                 errorTokens[2] + "'";
    break;
  case LangError::ExclusiveResourceConflict:
    errorText += "Exclusive resource '" + errorTokens[0] +
                 "' cannot be claimed by both '" + errorTokens[1] + "' and '" +
                 errorTokens[2] + "'";
    break;
  case LangError::ConflictingResourceUse:
    errorText += "'" + errorTokens[0] + "' uses resource '" + errorTokens[1] +
                 "', which cannot be used in the same program as '" +
                 errorTokens[2] + "', used by '" + errorTokens[3] + "' at " +
                 errorTokens[4];
    break;
  case LangError::PreviousTickRead:
    errorText += "'" + errorTokens[0] + "' is read here before line " +
                 errorTokens[1] +
                 " writes it, so this reads the previous tick's value; ";
    if (errorTokens.size() >= 3 && errorTokens[2] == "self") {
      errorText += "use '" + errorTokens[0] +
                   ".previous' if the previous tick's value was meant";
    } else if (errorTokens.size() < 3 || errorTokens[2].empty()) {
      errorText += "move this stream below line " + errorTokens[1] +
                   " if this tick's value was meant";
    } else {
      errorText += "moving this stream below line " + errorTokens[1] +
                   " would also change what it shares with " + errorTokens[2];
    }
    break;
  case LangError::OtherRateRead:
    errorText += "'" + errorTokens[0] + "' is written at " + errorTokens[2] +
                 " Hz by line " + errorTokens[1] + " and read here at " +
                 errorTokens[3] + " Hz; " + errorTokens[4];
    break;
  case LangError::SeveralWriters:
    errorText += "'" + errorTokens[0] + "' is also written at line " +
                 errorTokens[1] +
                 "; in each tick the stream written last in the text wins";
    break;
  case LangError::TriggerSetBelow:
    errorText += "'" + errorTokens[0] + "' is a trigger that line " +
                 errorTokens[1] +
                 " turns on below this stream; a trigger is off again at "
                 "the end of the tick, so this never sees it on; move this "
                 "stream below line " +
                 errorTokens[1];
    break;
  case LangError::GuardSeesEntryNextTick:
    errorText += "'" + errorTokens[0] + "' is written in " + errorTokens[1] +
                 "; the guard of " + errorTokens[2] + " (line " +
                 errorTokens[3] + ") reads it on the next tick, so " +
                 errorTokens[2] + " fires a tick after " + errorTokens[4] +
                 " is entered at the earliest";
    break;
  case LangError::GuardBeforeProcess:
    errorText += "'" + errorTokens[0] + "' is written in onProcess of " +
                 errorTokens[1] +
                 ", which runs after the guards; the guard of " +
                 errorTokens[2] + " (line " + errorTokens[3] +
                 ") sees the previous tick's value; compute it in "
                 "updateGuard if this tick's value was meant";
    break;
  case LangError::ParentGuardReadsChild:
    errorText += "'" + errorTokens[0] + "' is read in updateGuard of " +
                 errorTokens[1] + ", which runs before updateGuard of " +
                 errorTokens[2] + " that writes it at line " + errorTokens[3] +
                 ", so this reads the previous tick's value";
    break;
  case LangError::SameGuard:
    errorText += "transitions " + errorTokens[0] + " and " + errorTokens[1] +
                 " (line " + errorTokens[2] + ") out of " + errorTokens[3] +
                 " have the same guard; when it holds, " + errorTokens[0] +
                 ", listed first, fires by itself, so " + errorTokens[1] +
                 " never does";
    break;
  case LangError::PreviousOnPortEntity:
    errorText += "Cannot use '.previous' on port entity '" + errorTokens[0] +
                 "' of module '" + errorTokens[1] +
                 "'; use an internal entity or pass '.previous' at the call site";
    break;
  case LangError::PersistentOnPortEntity:
    errorText += "Cannot mark port entity '" + errorTokens[0] +
                 "' of module '" + errorTokens[1] +
                 "' as persistent; use an internal entity instead";
    break;
  case LangError::PersistentInStatelessContainer:
    errorText += "Cannot mark entity '" + errorTokens[0] +
                 "' as persistent inside " + errorTokens[1] + " '" +
                 errorTokens[2] + "'; " + errorTokens[1] +
                 "s do not have persistent state";
    break;
  case LangError::PreviousInStatelessContainer:
    errorText += "Cannot use '.previous' on local entity '" + errorTokens[0] +
                 "' inside " + errorTokens[1] + " '" + errorTokens[2] + "'; " +
                 errorTokens[1] + "s do not have persistent state";
    break;
  case LangError::PreviousAfterWrite:
    errorText += "Cannot read '" + errorTokens[0] + ".previous' after '" +
                 errorTokens[0] + "' is written on line " + errorTokens[1] +
                 " in the same container";
    break;
  case LangError::TerminateWhenNeverWritten:
    errorText += "Loop '" + errorTokens[1] + "' never writes its terminateWhen '" +
                 errorTokens[0] +
                 "', so nothing ends it before maxIterations; write it from a "
                 "stream in the loop";
    break;
  case LangError::LoopReliesOnIterationCap:
    errorText += "Loop '" + errorTokens[0] + "' ends only when '" +
                 errorTokens[1] + "' turns on, so it is capped at " +
                 errorTokens[2] +
                 " iterations; count it with a sequence or an iterator, or "
                 "write the maxIterations it needs";
    break;
  case LangError::ResourceInstanceLimitExceeded:
    errorText += "Resource '" + errorTokens[0] + "' allows at most " +
                 errorTokens[1] + " instance(s), but " + errorTokens[2] +
                 " were requested";
    break;
  case LangError::PioInstructionOverflow:
    errorText += "PIO domain '" + errorTokens[0] + "' requires " +
                 errorTokens[1] + " instructions, more than the " +
                 (errorTokens.size() > 3 ? errorTokens[3] : std::string("?")) +
                 " that fit in the instruction memory of '" + errorTokens[2] +
                 "'";
    break;
  case LangError::FrameworkSupport: {
    // Support.stride decides which levels warn; the words are here so they
    // can be translated. A level without words here is named as it is.
    const std::string &level = errorTokens[1];
    errorText += "Framework '" + errorTokens[0] + "' is ";
    if (level == "Experimental") {
      errorText += "experimental: it is incomplete and may not work on "
                   "hardware, and its names and properties may change "
                   "without notice";
    } else if (level == "Preview") {
      errorText += "in preview: it works on the hardware it was tested on, "
                   "but has known gaps, and its properties may still change";
    } else if (level == "Deprecated") {
      errorText += "deprecated: it will be removed in a later release";
    } else if (level == "Archived") {
      errorText += "archived: it is no longer maintained or tested";
    } else {
      errorText += "at support level '" + level + "'";
    }
    if (errorTokens.size() > 2 && !errorTokens[2].empty()) {
      errorText += " (" + errorTokens[2] + ")";
    }
  } break;
  case LangError::None:
    errorText += "Unknown error";
    break;
  default:
    break;
  }
  return errorText;
}

std::string LangError::getErrorText() const {
  std::string errorText = "In file " + filename + ":\n    ";
  std::stringstream lineNumString;
  lineNumString << lineNumber;
  if (columnNumber > 0) {
    lineNumString << ":" << columnNumber;
  }
  errorText += "Line " + lineNumString.str() + " : ";
  if (severity == Warning) {
    errorText += "Warning: ";
  }
  errorText += getMessage();
  return errorText;
}

std::string LangError::getMessage() const {
  return typeErrorText(type, errorTokens) + portErrorText(type, errorTokens) +
         symbolErrorText(type, errorTokens);
}
