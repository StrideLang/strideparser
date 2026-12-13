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

#include <cassert>
#include <iomanip>
#include <map>
#include <sstream>

#include "stride/parser/listnode.h"
#include "stride/parser/valuenode.h"

using namespace strd;

ValueNode::ValueNode(const char *filename, int line, int column)
    : AST(AST::None, filename, line, column) {
  m_CompilerProperties = std::make_shared<ListNode>(__FILE__, __LINE__);
}

ValueNode::ValueNode(int64_t value, const char *filename, int line, int column)
    : AST(AST::Int, filename, line, column) {
  m_value = value;
  m_CompilerProperties = std::make_shared<ListNode>(__FILE__, __LINE__);
}

ValueNode::ValueNode(float value, const char *filename, int line, int column)
    : AST(AST::Real, filename, line, column) {
  m_value = double(value);
  m_CompilerProperties = std::make_shared<ListNode>(__FILE__, __LINE__);
}

ValueNode::ValueNode(double value, const char *filename, int line, int column)
    : AST(AST::Real, filename, line, column) {
  m_value = value;
  m_CompilerProperties = std::make_shared<ListNode>(__FILE__, __LINE__);
}

ValueNode::ValueNode(const char *value, const char *filename, int line,
                     int column)
    : AST(AST::String, filename, line, column) {
  m_value = std::string(value); // Assign const char* to std::string in variant
  m_CompilerProperties = std::make_shared<ListNode>(__FILE__, __LINE__);
}

ValueNode::ValueNode(std::string value, const char *filename, int line,
                     int column)
    : AST(AST::String, filename, line, column) {
  m_value = value;
  m_CompilerProperties = std::make_shared<ListNode>(__FILE__, __LINE__);
}

ValueNode::ValueNode(bool value, const char *filename, int line, int column)
    : AST(AST::Switch, filename, line, column) {
  m_value = value;
  m_CompilerProperties = std::make_shared<ListNode>(__FILE__, __LINE__);
}

ValueNode::~ValueNode() {}

int64_t ValueNode::getIntValue() const {
  assert(getNodeType() == AST::Int);
  return std::get<int64_t>(m_value);
}

double ValueNode::getRealValue() const {
  assert(getNodeType() == AST::Real);
  return std::get<double>(m_value);
}

double ValueNode::toReal() const {
  if (getNodeType() == AST::Real) {
    return std::get<double>(m_value);
  } else if (getNodeType() == AST::Int) {
    return (double)std::get<int64_t>(m_value);
  }
  return 0;
}

std::string ValueNode::getStringValue() const {
  assert(getNodeType() == AST::String);
  return std::get<std::string>(m_value);
}

std::string ValueNode::toString() const {
  if (getNodeType() == AST::Real) {
    std::stringstream s;
    s << std::setprecision(16) << std::get<double>(m_value);
    return s.str();
  } else if (getNodeType() == AST::Int) {
    if (hasUnsignedSuffix()) {
      return std::to_string(static_cast<uint64_t>(std::get<int64_t>(m_value)));
    }
    return std::to_string(std::get<int64_t>(m_value));
  } else if (getNodeType() == AST::String) {
    return std::get<std::string>(m_value);
  } else if (getNodeType() == AST::Switch) {
    if (std::get<bool>(m_value)) {
      return "On";
    } else {
      return "Off";
    }
  }
  return "";
}

bool ValueNode::getSwitchValue() const {
  assert(getNodeType() == AST::Switch);
  return std::get<bool>(m_value);
}

const std::string &ValueNode::getLiteralSuffix() const {
  return m_literalSuffix;
}

void ValueNode::setLiteralSuffix(const std::string &suffix) {
  m_literalSuffix = suffix;
}

std::string ValueNode::getLiteralType() const {
  return literalSuffixType(m_literalSuffix);
}

bool ValueNode::hasUnsignedSuffix() const {
  return !m_literalSuffix.empty() && m_literalSuffix[0] == 'u';
}

std::string ValueNode::literalSuffixType(const std::string &suffix) {
  static const std::map<std::string, std::string> types = {
      {"i8", "Int8"},     {"i16", "Int16"},     {"i32", "Int32"},
      {"i64", "Int64"},   {"u8", "UInt8"},      {"u16", "UInt16"},
      {"u32", "UInt32"},  {"u64", "UInt64"},    {"f32", "Float32"},
      {"f64", "Float64"}, {"u", "UInt"},        {"usize", "Size"}};
  auto it = types.find(suffix);
  return it != types.end() ? it->second : std::string();
}

std::string ValueNode::toText(int indentOffset, int indentSize,
                              bool newLine) const {
  (void)indentOffset;
  (void)indentSize;
  std::string outText;
  if (getNodeType() == AST::Int) {
    outText += toString() + m_literalSuffix;
  } else if (getNodeType() == AST::Real) {
    outText += std::to_string(std::get<double>(m_value)) + m_literalSuffix;
  } else if (getNodeType() == AST::String) {
    const auto &str = std::get<std::string>(m_value);
    outText.push_back('"');
    for (unsigned char c : str) {
      switch (c) {
      case '\\': outText += "\\\\"; break;
      case '"':  outText += "\\\""; break;
      case '\n': outText += "\\n"; break;
      case '\r': outText += "\\r"; break;
      case '\t': outText += "\\t"; break;
      case '\0': outText += "\\0"; break;
      case '\a': outText += "\\a"; break;
      case '\b': outText += "\\b"; break;
      case '\f': outText += "\\f"; break;
      case '\v': outText += "\\v"; break;
      default:
        if (c < 0x20 || c == 0x7f) {
          static const char hex[] = "0123456789abcdef";
          outText += "\\x";
          outText.push_back(hex[(c >> 4) & 0x0f]);
          outText.push_back(hex[c & 0x0f]);
        } else {
          outText.push_back(static_cast<char>(c));
        }
        break;
      }
    }
    outText.push_back('"');
  } else if (getNodeType() == AST::Switch) {
    outText += (std::get<bool>(m_value) ? "on " : "off ");
  }
  if (newLine) {
    outText += "\n";
  }
  return outText;
}

ASTNode ValueNode::deepCopy() {
  std::shared_ptr<ValueNode> newNode;
  if (getNodeType() == AST::Int) {
    newNode = std::make_shared<ValueNode>(std::get<int64_t>(m_value),
                                          m_filename.c_str(), getLine(), getColumn());
  } else if (getNodeType() == AST::Real) {
    newNode = std::make_shared<ValueNode>(std::get<double>(m_value),
                                          m_filename.c_str(), getLine(), getColumn());
  } else if (getNodeType() == AST::String) {
    newNode = std::make_shared<ValueNode>(std::get<std::string>(m_value),
                                          m_filename.c_str(), getLine(), getColumn());
  } else if (getNodeType() == AST::Switch) {
    newNode = std::make_shared<ValueNode>(std::get<bool>(m_value),
                                          m_filename.c_str(), getLine(), getColumn());
  } else if (getNodeType() == AST::None) {
    newNode = std::make_shared<ValueNode>(m_filename.data(), getLine(), getColumn());
  } else {
    assert(0); // Invalid type
    return nullptr;
  }
  copyLocationTo(newNode);
  newNode->m_literalSuffix = m_literalSuffix;
  if (this->m_CompilerProperties) {
    newNode->m_CompilerProperties = std::static_pointer_cast<ListNode>(
        this->m_CompilerProperties->deepCopy());
  } else {
    newNode->m_CompilerProperties = nullptr;
  }
  return newNode;
}

void ValueNode::setDomain(ASTNode domain) { m_domain = domain; }

ASTNode ValueNode::getDomain() { return m_domain; }

void ValueNode::setBoolValue(bool value) {
  assert(getNodeType() == AST::Switch);
  m_value = value;
}
