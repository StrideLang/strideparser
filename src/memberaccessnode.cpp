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

#include "stride/parser/memberaccessnode.h"
#include "stride/parser/listnode.h"

using namespace strd;

MemberAccessNode::MemberAccessNode(std::string entity, std::string propertyName,
                                   const char *filename, int line, int column)
    : AST(AST::MemberAccess, filename, line, column), m_entity(entity),
      m_propertyName(propertyName) {}

MemberAccessNode::MemberAccessNode(std::string entity, std::string propertyName,
                                   std::shared_ptr<ListNode> indexList,
                                   const char *filename, int line, int column)
    : AST(AST::MemberAccess, filename, line, column), m_entity(entity),
      m_propertyName(propertyName), m_indexList(std::move(indexList)) {}

MemberAccessNode::~MemberAccessNode() {}

ASTNode MemberAccessNode::deepCopy() {
  std::shared_ptr<ListNode> copiedIndex =
      m_indexList
          ? std::static_pointer_cast<ListNode>(m_indexList->deepCopy())
          : nullptr;
  std::shared_ptr<MemberAccessNode> newMemberAccessNode =
      std::make_shared<MemberAccessNode>(m_entity, m_propertyName, copiedIndex,
                                         m_filename.data(), m_line, m_column);
  copyLocationTo(newMemberAccessNode);
  if (this->m_CompilerProperties) {
    newMemberAccessNode->m_CompilerProperties =
        std::static_pointer_cast<ListNode>(
            this->m_CompilerProperties->deepCopy());
  } else {
    newMemberAccessNode->m_CompilerProperties = nullptr;
  }
  return newMemberAccessNode;
}

std::string MemberAccessNode::toText(int indentOffset, int indentSize,
                                     bool newLine) const {
  std::string text;
  text += m_entity + "." + m_propertyName;
  if (m_indexList) {
    text += "[";
    const auto &children = m_indexList->getChildren();
    for (size_t i = 0; i < children.size(); ++i) {
      if (i > 0) {
        text += ", ";
      }
      if (children[i]) {
        text += children[i]->toText(0, 0, false);
      }
    }
    text += "]";
  }
  if (newLine) {
    text += "\n";
  }
  return text;
}
